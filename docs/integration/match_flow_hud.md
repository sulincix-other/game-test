# Match-Flow HUD, Territory HUD, Rich Result Overlay and Chat Focus Guard

Presentation-layer match-flow UI for Wars of Zurna skirmishes. Everything here is
read-only presentation of authoritative world state: no gameplay rule, score,
timer, ownership or match outcome is computed on the client. The only gameplay
request added is a validated surrender intent forwarded to the world.

## Modules and ownership

| File | Class | Responsibility |
|---|---|---|
| `scripts/presentation/skirmish/territory_hud_model.gd` | `TerritoryHudModel` | Pure snapshot/view model for the territory panel + minimap markers (`collect_snapshot`, `snapshot_site`, `build_view`, `format_clock`). Matches are unlimited: the view shows `Elapsed mm:ss` + `No time limit` (or `SUDDEN DEATH` + `Tiebreak · mm:ss elapsed` for a score-tie tiebreak); `remaining_seconds` stays `0.0` sentinel. Returns `{"enabled": false}` when territory is disabled or API is missing. |
| `scripts/presentation/skirmish/territory_hud_panel.gd` | `TerritoryHudPanel` | Top-left HUD panel: elapsed clock + `No time limit` note (or SUDDEN DEATH on a score-tie tiebreak), team score rows + score target, site rows (letter, name, owner/capturing/contested status, progress bar, income/rate line). Refreshed by world signals and a 2-5 Hz fallback tick. |
| `scripts/presentation/skirmish/minimap_objective_layer.gd` | `MinimapObjectiveLayer` | Pure draw helper + marker collector for global capture-site markers (drawn above fog, below blips): team-colored ring/letter/diamond, neutral markers, contested pulse, progress arc. |
| `scripts/presentation/skirmish/skirmish_minimap.gd` | `SkirmishMinimap` | Integrates objective markers: `get_objective_markers()`, `get_objective_marker_count()`, `has_contested_objective()`, refreshed in `refresh()`; redraws while contested. |
| `scripts/presentation/skirmish/match_result_model.gd` | `MatchResultModel` | Pure view model for the rich result overlay: outcome resolution (`victory`/`defeat`/`draw`), reason canonicalization, title/message/reason/winner/meta/prompt, ordered stats table (`—` for unavailable), `format_resources_gathered`. |
| `scripts/presentation/skirmish/match_result_panel.gd` | `MatchResultPanel` | Rich result body inside `ResultOverlay`: reason line, winner line, meta line, stats grid, Rematch + Return to Menu buttons. |
| `scripts/presentation/skirmish/match_stats_tracker.gd` | `MatchStatsTracker` | Presentation-side counters derived from world signals (units trained/lost, buildings built/lost, heroes recalled); `reset()` on rematch. |
| `scripts/presentation/ui/pause_menu.gd` + `scenes/ui/pause_menu.tscn` | `PauseMenu` | Optional Surrender button (hidden/disabled unless `set_surrender_available(true)`) + confirmation modal (`Root/SurrenderConfirm`). |
| `scripts/presentation/skirmish/skirmish_hud.gd` + `scenes/ui/skirmish_hud.tscn` | `SkirmishHud` | Hosts `TerritoryPanel`, `ResultDetails` and chat focus handling; preserves legacy `show_result(title, message)` / `hide_result()` and `SkirmishHudFormat.RESULT_PROMPT_TEXT` contract. |
| `scripts/presentation/skirmish/skirmish_match.gd` | `SkirmishMatch` | Wires signals, merges territory defaults into local match options, builds result snapshots, routes surrender/rematch/menu, guards unhandled input while a text field is focused. |
| `scripts/presentation/ui/text_focus_guard.gd` | `TextFocusGuard` | Static helper detecting visible, editable `LineEdit`/`TextEdit` GUI focus (chat box, Help search, lobby fields). |
| `scripts/presentation/camera/rts_camera_controller.gd` | `RtsCameraController` | Skips polled pan/edge-pan/rotate and `_unhandled_input` zoom/drag while a text field is focused. |
| `scripts/presentation/skirmish/skirmish_input_controller.gd` | `SkirmishInputController` | Single top-of-`_unhandled_input` guard yields to focused text fields; existing livestock input untouched. |
| `scripts/presentation/skirmish/hero_third_person_controller.gd` | `HeroThirdPersonController` | Input guard + zeroed polled move/sprint/aim while text is focused. |

## Territory HUD and minimap markers

- **Layout:** `TerritoryPanel` docks top-left under the viewport margin, clear of
  the top-center match strip, resource column, minimap, command menu and chat
  log. Hidden when territory is disabled or the world lacks territory getters.
- **Data source:** world duck-typed getters (`is_territory_enabled`,
  `get_territory_options`, `get_match_elapsed_seconds`,
  `is_sudden_death`, `get_active_player_ids`, `get_player_team`,
  `get_team_score`, `get_match_result`, `get_capture_sites`). There is no
  countdown: `get_match_time_remaining()` is always the `0.0` unlimited sentinel.
- **Refresh:** HUD connects to `capture_site_owner_changed`,
  `capture_site_contested_changed`, `match_score_changed` (the legacy
  `match_time_warning` signal is never emitted), plus a 0.25-0.4 s fallback
  tick; paused menus disable the panel/minimap auto-process and restore it on
  resume.
- **Site rows:** `status_text` covers `You holds`, `Enemy holds`, `Neutral`,
  `Contested · NN%`, `You capturing NN%`, `Enemy capturing NN%`; progress bars
  use team colors; each row shows `+score/s` and income interval summary.
- **Minimap markers:** collected from the same snapshot; neutral sites draw a
  pale diamond/ring, owned sites draw team-colored rings with letters A/B/C,
  capturing sites draw a progress arc, contested sites pulse red. Markers are
  global (drawn above fog, beneath unit blips) and survive fog.

### Territory HUD public APIs

`SkirmishHud`: `get_territory_panel() -> TerritoryHudPanel`,
`is_territory_hud_visible() -> bool`, `get_territory_view() -> Dictionary`,
`refresh_territory_hud() -> void`, `set_territory_auto_process(enabled: bool)`.

`TerritoryHudPanel`: `configure(world, local_player_id = 1)`,
`set_local_player_id`, `get_local_player_id`, `set_auto_process`,
`is_auto_processing`, `refresh`, `get_view`, `is_active`,
`get_clock_primary_text`, `get_clock_secondary_text`, `get_score_entry_texts`,
`get_site_row_count`, `get_site_row_view(index)`, `get_site_progress_bar(index)`,
`get_site_status_label(index)`.

`SkirmishMinimap`: `get_objective_markers()`, `get_objective_marker_count()`,
`has_contested_objective()`.

## Rich result overlay

- **Trigger:** world `match_ended` -> `SkirmishMatch._on_world_match_ended`
  builds a snapshot via `build_match_result_snapshot()` and calls
  `SkirmishHud.show_match_result(snapshot)`. The snapshot combines the
  authoritative result dictionary (`winner_player_id`, `winner_team_id`,
  `reason`, `elapsed_seconds`, `team_scores`, `sudden_death`), territory
  snapshot, hero/nation/map metadata and `MatchStatsTracker` counters.
- **Layout:** full-screen `ResultOverlay` + `ResultBackdrop`; centered panel
  with kicker `SKIRMISH COMPLETE`, outcome title (`VICTORY` gold / `DEFEAT`
  red / `DRAW`), message, reason line, winner line, meta line
  (`Map #seed · Nation · Hero: Name`), two-column stats table, `Rematch` and
  `Return to Menu` buttons and shortcut prompt
  `Enter — Rematch  ·  Esc — Menu`.
- **Input blocking:** while the overlay is visible, world clicks/keys are
  consumed; rich panels allow mouse hover/clicks to reach their buttons while
  the backdrop blocks the world. `Enter` triggers Rematch, `Esc` triggers
  Return to Menu.
- **Legacy contract preserved:** `show_result(title: String, message: String)`
  still shows a simple result (details hidden, prompt
  `SkirmishHudFormat.RESULT_PROMPT_TEXT` = `Press Enter to skirmish again`) and
  `hide_result()` clears both variants. `is_result_rich()` distinguishes them.

### Reason matrix

Canonical reasons (`MatchResultModel.canonical_reason`), aliases and copy:

| Canonical | World tokens | Reason line |
|---|---|---|
| `town_center` | `town_center_destroyed`, `town_center`, `conquest` | Town Center destroyed |
| `territory_score` | `score_target`, `territory_score` | Territory score target reached |
| `time_limit` | `time_limit` | Time limit reached (legacy result parsing only; no live match emits it) |
| `sudden_death` | `sudden_death` | Sudden death decided |
| `elimination` | `elimination` | Last army standing |
| `resign` | `resign`, `forfeit`, `surrender` | You surrendered / Enemy surrendered |
| `disconnect` | `disconnect` | Opponent disconnected |
| `default` | anything else / empty | Match complete |

Outcome resolution: zero winner ids -> `DRAW`; local player id or local team id
wins -> `VICTORY`; otherwise `DEFEAT`. Local winner text is `You`; non-local
winner uses world `get_player_display_name` (e.g. `Player 2`).

### Stat matrix

| Stat key | Label | Source | Unavailable rendering |
|---|---|---|---|
| `duration` | Duration | Authoritative `elapsed_seconds` formatted `mm:ss` | `—` if missing |
| `territory_score` | Territory score | Per-team `team_scores` (`You N · Enemy M` or team labels) | `—` when no teams/scores |
| `sites_held` | Sites held | Current owned sites of local team / total placed sites | `—` when sites empty |
| `resources_gathered` | Resources gathered | World `get_match_resources_gathered(player_id)` returning `{wood, stone, gold, food}` | `—` today (world API pending) |
| `units_trained` | Units trained | `MatchStatsTracker` (world `unit_trained` / spawn signals) | `—` if null |
| `units_lost` | Units lost | Tracker entity-removed/lost events (owner-change aware) | `—` if null |
| `buildings_built` | Buildings built | Tracker `building_completed` | `—` if null |
| `buildings_lost` | Buildings lost | Tracker building removed | `—` if null |
| `heroes_recalled` | Heroes recalled | Tracker second+ hero spawn; unavailable when `is_heroes_enabled()` is false | `—` when heroes disabled |

### Result overlay public APIs

`SkirmishHud`:
- `show_match_result(snapshot: Dictionary) -> void`
- `show_result(title: String, message: String) -> void`
- `hide_result() -> void`
- `is_result_visible()`, `is_result_rich()`, `get_result_overlay() -> Control`,
  `get_result_title()`, `get_result_message()`, `get_result_reason_text()`,
  `get_result_stats() -> Array[Dictionary]`, `are_result_buttons_visible()`
- `get_result_details_panel() -> MatchResultPanel`,
  `press_result_rematch() -> bool`, `press_result_return_to_menu() -> bool`
- signals `result_rematch_requested`, `result_menu_requested`

`MatchResultPanel`: `apply_view(view)`, `clear()`, `get_reason_text()`,
`get_winner_text()`, `get_meta_text()`, `get_stat_rows()`,
`get_stat_value(key)`, `get_stat_row_count()`, `get_rematch_button()`,
`get_return_button()`.

`SkirmishMatch`: `build_match_result_snapshot() -> Dictionary`,
`get_match_stats_tracker() -> MatchStatsTracker`, `request_rematch()`,
`return_to_main_menu()`.

## Surrender and rematch flow

1. `PauseMenu` ships `SurrenderButton` hidden by default and
   `set_surrender_available(available)`. Opening the pause menu from
   `SkirmishMatch.open_pause_menu()` refreshes availability from
   `SkirmishMatch.can_surrender()`.
2. Pressing Surrender opens the confirmation modal: heading `SURRENDER`,
   message `Surrender and end the match?`, buttons `Cancel` (focused) and
   `Confirm Surrender`. Pause buttons are disabled while the modal is open; Esc
   closes the confirmation first, then pause.
3. Confirm emits `surrendered` -> `SkirmishMatch._on_surrender_requested()` ->
   `request_surrender()`. This closes pause, calls world `request_resign(player_id)`
   (or `request_forfeit`), accepts `bool` or `{ok: bool}`, and returns false
   without faking a result when the world lacks the API or rejects it.
4. On world `match_ended` with reason `resign`/`forfeit` the rich overlay shows
   the DEFEAT/VICTORY resign view (`You surrendered the match.`).
5. **Rematch:** Rematch button or `Enter` -> `SkirmishMatch.request_rematch()`
   resets stats tracker, hides result, clears selection and refreshes territory
   HUD/minimap before `request_restart()`. When the match is the current scene,
   `request_restart()` calls `reload_current_scene()` preserving
   `MatchSetupState` (seed/nation/options); embedded instances emit
   `restart_requested`. **Return to Menu** hides result and calls
   `return_to_main_menu()`.

### Pending world APIs (COMBAT / `SkirmishWorld`)

`SkirmishWorld` currently has **no resign/forfeit API**, so in production the
pause Surrender button stays hidden and `request_surrender()` returns false.
Needed server-authoritative snippet:

```gdscript
## Server-authoritative resign intent. Validates live match + active player,
## ends the match for the opposing side with reason &"resign" and emits
## match_ended through _end_match(). Team modes should resolve the winning
## team from _active_player_ids rather than assuming a single opponent.
func request_resign(player_id: int) -> bool:
	if _match_over or not is_active_player(player_id):
		return false
	var winner_id: int = 0
	for candidate: int in _active_player_ids:
		if candidate != player_id:
			winner_id = candidate
			break
	_end_match(winner_id, &"resign")
	return true
```

Optional cumulative stats getter for the result table (resources gathered is
currently rendered `—`):

```gdscript
## Totals actually gathered (not starting wallet or current stockpile) per
## resource; presentation formats {wood, stone, gold, food}.
func get_match_resources_gathered(player_id: int) -> Dictionary:
	# Track increments in the gather/delivery path on the server.
	return {}
```

`build_match_result_snapshot()` already duck-checks
`get_match_resources_gathered(player_id)`, and `request_surrender()` duck-checks
`request_resign` / `request_forfeit`, so no presentation change is needed once
the world APIs land.

## Chat and text-field focus guard (WASD / hotkey leak fix)

Problem: clicking the top-right chat bubble focused `ChatInput`, but polled
camera actions (WASD/QE/edge pan), hero-mode polling, camera wheel/drag and
unhandled hotkeys kept firing while typing.

Fix:
- `TextFocusGuard.is_text_input_focused(viewport)` / `has_text_focus(node)`
  return true only when the GUI focus owner is a visible-in-tree editable
  `LineEdit` or `TextEdit` (read-only/hidden fields never block input).
- `RtsCameraController`: `_process` skips keyboard pan and edge pan while text
  is focused (and clears `_dragging`; Q/E rotation is permanently removed —
  fixed-yaw camera); `_unhandled_input` drops zoom/drag while text is focused.
  Getter `is_text_input_focus_blocking()` exposed. Camera smoothing still
  converges to its existing target.
- `SkirmishInputController._unhandled_input`: immediate guard returns when text
  is focused (no selection, orders, build placement, hotkeys or livestock carry
  actions); COMBAT-TACTICS live-animal logic is untouched.
- `SkirmishMatch._unhandled_input`: returns while text is focused (HUD toggle,
  pause/open-pause hotkeys, focus-selection, hero-mode Esc, rematch/Enter).
- `HeroThirdPersonController`: `_unhandled_input` returns while text is
  focused; `_physics_process` zeroes polled move axis, sprint and ranged-aim
  while typing.
- `SkirmishHud._handle_shortcut_input`: onboarding hint confirm/cancel,
  `toggle_help` (F1) and `toggle_combat_log` are skipped while any text field is
  focused (chat box or Help Codex search).
- Chat bubble: `ChatBox.gui_input` connects to `_on_chat_box_gui_input` so
  clicking the bubble padding/glyph/row calls `focus_chat_input()` (opens the
  log, grabs `ChatInput` focus) and accepts the event, so the click never
  reaches the world. New public helpers: `focus_chat_input() -> bool`,
  `is_text_input_focused() -> bool` (existing `is_chat_input_focused()`
  remains).
- Blur/consume: while chat input is focused, a left/right/middle click outside
  the chat UI releases focus, closes the chat log, and when not over a GUI
  control is consumed (`set_input_as_handled`) so it never becomes a stray
  selection or move order. A second world click then behaves normally.
- Esc is handled by `ChatInput.gui_input` (consumes, releases focus, closes
  log, never opens pause). Enter submits through the existing compact-chat
  contract. **Existing contract preserved:** Enter keeps focus for follow-up
  messages as asserted by `test_top_right_chat_box_enter_sends_esc_cancels_focus_hide_and_relay`
  in `tests/integration/test_skirmish_hud_resource_panel.gd`; if product wants
  Enter to blur, change `_submit_compact_chat()` and that assertion together.
- Help Codex search (`HelpOverlay %SearchInput`) automatically blocks camera,
  match, HUD and hero hotkeys while focused; Esc closes the Help overlay first
  and leaves the pause menu open underneath.

## Tests and exact results

Logs are under `/tmp/opencode/` (`mfh_*.log`). Final validation order: import,
test batches, content validator, UI copy hygiene, code hygiene last.

| Command / suite | Result | Notes |
|---|---|---|
| `godot --headless --path /home/a/test/game --import` | exit 0 | no parse/import errors |
| `tests/unit/test_text_focus_guard.gd` (new) | 1 pass, 0 fail | editable/readonly/hidden LineEdit + TextEdit, null/orphan safety |
| `tests/integration/test_chat_focus_shortcuts.gd` (new) | 2 pass, 0 fail | real `skirmish_match.tscn`: chat bubble click focuses input; held WASD/QE/zoom + F1/F2/T/L/1-4/groups/idle actions blocked; typed chars enter LineEdit; Enter submits, Esc releases/closes without pause; left/right world click blurs + is consumed with no stray order; camera pans/rotates + `toggle_hud` works after blur; pause Help search focus blocks camera/hotkeys and Esc closes Help first |
| `tests/unit/test_camera_controller.gd` (extended) | 15 pass, 0 fail | added `test_text_field_focus_blocks_polled_pan_rotate_and_zoom` |
| `tests/unit/test_text_focus_guard.gd` + `camera_controller` + `pause_menu` + `territory_hud_model` + `match_result_model` + `skirmish_hud_visibility` + `input_map` + `help_overlay` + `onboarding_hints` + `territory_rules` + `skirmish_hud_icons` + `skirmish_hud_roster` | 88 tests, 3 failed | 3 failures are pre-existing parallel content drift: `test_skirmish_hud_icons` (gate building ids `building.wooden_gate`/`stone_gate`/`reinforced_gate`/`great_gate` lack registry icons) and `test_skirmish_hud_roster` (cost/affordability display expectations); none touch changed files |
| `tests/unit/test_pause_menu.gd` (extended) | 7 pass, 0 fail | existing 6 + Surrender availability/confirm modal |
| `tests/unit/test_territory_hud_model.gd` (new) | 3 pass, 0 fail | snapshot/view/clock/scores/sites/sudden death/hidden states |
| `tests/unit/test_match_result_model.gd` (new) | 5 pass, 0 fail | victory/defeat/legacy time-limit/resign/draw, reason aliases, stats/resources formatting |
| `tests/integration/test_match_flow_hud.gd` (new) | 5 pass, 0 fail | territory panel tick + minimap markers (stub), rich overlay buttons/input block/legacy contract, pause surrender confirm availability, real match territory HUD capture -> score-target victory -> rematch/menu + stats tracker, `ResignWorld` pause confirm -> resign defeat result |
| `tests/integration/test_chat_focus_shortcuts.gd` + `test_match_flow_hud` + `test_skirmish_hud_resource_panel` + `test_skirmish_hud_contextual` | 17 tests, 0 failed | `test_skirmish_hud_resource_panel` 7 pass including existing Enter-focus/click-world contract |
| `tests/integration/test_territory_world.gd` + `test_chat_panel` + `test_chat_ui_wiring` + `test_help_flow` | 33 tests, 1 failed | 1 failure pre-existing: `test_territory_world.test_legacy_default_off_options_and_settings_contract` expects 15 persisted GameSettings keys, current repo has 21 (unrelated settings added in parallel); remaining 9 territory tests pass (read-only file untouched) |
| `tests/integration/test_hero_camera` + `test_hero_skills_hud` + `tests/unit/test_ui_copy_hygiene` | 12 tests, 0 failed | hero camera 8, hero skills HUD 1, UI copy hygiene 3 |
| `tools/run_content_validation.gd` | exit 0, `Content validation: PASS` | no data files modified |
| `tests/unit/test_code_hygiene.gd` (run LAST) | 4 pass, 0 failed | typed public functions, size budget, markers, discoverability |

Earlier combined batch log `/tmp/opencode/mfh_chat_batch.log` (before the
right/middle-click blur extension): 38 tests, 0 failed across
`test_territory_hud_model`, `test_match_result_model`, `test_pause_menu`,
`test_match_flow_hud`, `test_chat_focus_shortcuts`, `test_text_focus_guard` and
`test_camera_controller`; the extension was re-verified by the final batches
above.

## Screenshots (1600x900, inspected)

Directory: `/tmp/opencode/match_flow_hud/`. Harnesses:
`/tmp/opencode/mfh_shots_territory.gd`, `/tmp/opencode/mfh_shots_result.gd`,
`/tmp/opencode/mfh_shots_defeat_surrender.gd` (logs with matching `.log`).

| File | Content |
|---|---|
| `01_territory_hud_active.png` | Real match (seed 4242, Test Valley): territory panel top-left shows clock 14:04, elapsed 00:55, `You 70 / Enemy 35`, score target 600, Crossroads `You holds`, River Ford `Enemy capturing 50%` with progress bar, Old Watch `Enemy holds`; minimap markers A (blue owned), B (red capturing arc), C (red owned); no HUD overlap. |
| `02_contested_capture.png` | River Ford contested (progress decayed 50% -> 38%): panel row `Contested · 38%` in red with red bar; minimap B marker shows contested state; both teams' workers visible in the capture zone. |
| `03_victory_result_stats.png` | Real match ended at score target (06:48, `You 600 · Enemy 0`, `sites_held 1 / 3`, resources `—`, other counters 0, meta `Test Valley #4242 · Aurelith Compact · Hero: Aurelith Dawnmarshal`), VICTORY title, Rematch/Return to Menu buttons and `Enter — Rematch · Esc — Menu`. |
| `04_defeat_time_limit_result.png` | DEFEAT, reason `Time limit reached`, winner `Player 2 (Team 2)`, `You 62 · Enemy 110`, `1 / 3` sites, duration 01:10, message `Time ran out with the enemy ahead on territory score.` |
| `05_surrender_confirm_modal.png` | Pause menu with `ResignWorld` double: Surrender button visible under Restart, confirmation modal `SURRENDER / Surrender and end the match? / Cancel (focused) / Confirm Surrender` over dimmed pause buttons. |
| `06_rematch_fresh_match.png` | After pressing Rematch (scene reload with preserved setup): fresh match clock `14:58` / `Elapsed 00:01`, `You 0 / Enemy 0`, all three sites Neutral, result overlay hidden, minimap neutral markers. |
| `07_resign_defeat_result.png` | Extra: after `request_surrender()` on `ResignWorld`: DEFEAT, reason `You surrendered`, message `You surrendered the match.`, winner `Player 2 (Team 2)`. |
