# Idle worker selection (P1-07)

Presentation-only hotkey that cycles through the local player's idle workers and
can select all of them at once. No gameplay truth lives here: the controller only
reads `world.get_units(player_id)`, mutates `SkirmishSelection` highlights and
moves the local camera rig.

## Key binding

| InputMap action | Binding | InputMap entry |
|---|---|---|
| `select_idle_worker` | `.` (period) | `physical_keycode` 46 (KEY_PERIOD), no modifiers |
| `select_idle_worker` + Shift | Shift + `.` | same action, Shift inspected by the controller |
| `select_idle_worker` + Shift held as action | Shift + `.` | `Input.is_action_pressed("add_to_selection")` fallback |

Scripts reference action names only (`SkirmishSelectionHotkeys.IDLE_ACTION`);
the physical key exists solely in `project.godot`.

## Behavior (when `_commands_enabled`)

- Plain `.`: selects the NEXT idle worker in ascending `entity_id` order,
  single-selects it (`selection.select_only`), centers the camera on it through
  the existing `focus_selection()` path (`RtsCameraController.set_focus_immediate`
  on the worker's ground point) and emits `"Idle worker selected (N idle)."`
  where N is the current idle count.
- Cycling: the first press selects index 0; each further press advances
  `(index + 1) % count` and wraps. `get_idle_cycle_index()` reports the current
  index. The cycle resets to unset (`-1`) when the live selection is no longer
  exactly the cycle's worker (selection changed away, was cleared, multi-select,
  worker died), when the idle list no longer maps that index to the same worker
  (worker became busy/died, list shrank/shifted), or when a press lands on an
  empty idle set. The next press then restarts at index 0.
- Shift + `.`: replaces the selection with ALL idle workers
  (`selection.select_many(entities, false)`), leaves the camera unchanged,
  resets the single-worker cycle (`-1`) and emits `"All N idle workers selected."`
  (`"All 1 idle worker selected."` for a single idle worker).
- No idle workers: emits error feedback `"No idle workers."`, resets the cycle
  and neither changes the selection nor the camera.
- Ignored entirely when commands are disabled (pause menu, settings, hero mode,
  match over), for key echo/release events, and whenever a GUI control (e.g. the
  chat `LineEdit`, HUD buttons) already consumed the key. Only `_unhandled_input`
  is observed.

## Idle worker rule

A unit from `world.get_units(local_player_id)` counts as idle when ALL hold:

1. duck-typed unit (`is_worker()` / `get_task()` present) and `is_worker()` is true;
2. `owner_player_id == local_player_id`;
3. `is_alive()` is true (when the method exists) and `is_selectable()` is true
   (when the method exists);
4. `get_task() == SkirmishUnitEntity.TASK_IDLE` (`&"idle"`);
5. `get_carried_amount() <= 0` and `is_carrying_sheep()` is false.

Soldiers, heroes, enemies, dead units and workers doing anything else (gather,
deliver, move, build, attack, carry) are excluded. Ids are de-duplicated and
sorted ascending (`SkirmishSelectionHotkeys.collect_idle_worker_ids`).

## Public API (`SkirmishInputController`)

| Method | Result |
|---|---|
| `select_next_idle_worker() -> bool` | single-select/cycle next idle worker, focus camera, feedback; false when disabled or none |
| `select_all_idle_workers() -> bool` | select every idle worker, feedback; false when disabled or none |
| `get_idle_worker_ids() -> Array[int]` | sorted ids recomputed live from the world on each call |
| `get_idle_worker_count() -> int` | `get_idle_worker_ids().size()` |
| `get_idle_cycle_index() -> int` | current cycle index, or `-1` when unset/stale |

Pure helper (`SkirmishSelectionHotkeys`, `scripts/presentation/skirmish/skirmish_selection_hotkeys.gd`):
`is_idle_worker`, `collect_idle_worker_ids`, `advance_idle_cycle`,
`sync_selection`, `get_idle_cycle_index`, `get_live_idle_cycle_index`,
`reset_idle_cycle`, `idle_single_message`, `idle_all_message`, `MSG_NO_IDLE`,
`plan_hotkey` (`idle_next` / `idle_all`).

## Pending HUD/lead snippets (not edited by this task)

`skirmish_match.gd` needs no wiring for the `.` key: `SkirmishInput` is a child
node, so its `_unhandled_input` receives the action directly, and
`SkirmishSelection.selection_changed` is connected in `configure()`.

HUD button (UI-POLISH), using existing public getters:

```gdscript
button.pressed.connect(func() -> void:
	if _input_controller != null:
		_input_controller.select_next_idle_worker()
)
count_label.text = str(_input_controller.get_idle_worker_count())
```

Optional match pass-through if HUD should not touch the controller directly
(lead only):

```gdscript
func select_next_idle_worker() -> bool:
	return _input_controller != null and _input_controller.select_next_idle_worker()
```

`get_idle_worker_count()` is live (no cached signal); refresh it when the HUD
refreshes its resource/selection panels or on a short timer.

## Files

- `project.godot` — InputMap action `select_idle_worker` (period).
- `scripts/presentation/skirmish/skirmish_selection_hotkeys.gd` — new pure
  helper (idle rule/cycle/messages plus control-group/army state).
- `scripts/presentation/skirmish/skirmish_picking.gd` — new pure helper; screen
  picking/ground projection moved out of the controller to stay <= 1000 lines.
- `scripts/presentation/skirmish/skirmish_input_controller.gd` — thin glue
  (993 lines), public API above.
- `tests/unit/test_input_map.gd` — new action + binding assertions.
- `tests/unit/test_idle_worker_selection.gd` — idle rule, cycle, wrap, prune,
  empty, messages, `plan_hotkey` classification.
- `tests/unit/test_selection_hotkeys.gd` — control-group, army and lookup helper
  unit tests.
- `tests/integration/test_idle_worker_key.gd` — real `SkirmishMatch` scenes.

## Tests run

Runner: `SUITES="..." timeout 280 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd`

- Import `--import`: exit 0.
- `tests/unit/test_input_map.gd`, `tests/unit/test_idle_worker_selection.gd`,
  `tests/unit/test_selection_hotkeys.gd`, `tests/unit/test_control_groups.gd`,
  `tests/integration/test_idle_worker_key.gd`,
  `tests/integration/test_control_groups_army.gd` together: 23 tests, 0 failed,
  no SCRIPT ERROR.
- `tests/unit/test_settings_menu.gd`, `tests/unit/test_fog_of_war_presentation.gd`,
  `tests/unit/test_pause_menu.gd`, `tests/integration/test_context_cursor.gd`,
  `tests/integration/test_hero_mode.gd`,
  `tests/integration/test_wall_line_match.gd`,
  `tests/integration/test_rally_and_delivery_match.gd` together: 40 tests,
  0 failed, no SCRIPT ERROR.
- Final import after all edits: exit 0, no parse/script errors.
- Hygiene `tests/unit/test_code_hygiene.gd` (last): 3/4 pass; size budget fails
  only on external SKIRMISH-NET files (`dedicated_server_bridge.gd` 1001 lines,
  `room_registry.gd` 1001 lines). Our files are within budget.
- `tests/integration/test_skirmish_match.gd`: `test_focus_selection_space_action_hud_button_and_double_click`
  passes (picking/double-click/focus path); 18 other tests fail on external
  in-flight HUD tile sizes, balance costs, population caps and world building
  placement, and the file logs 153 `SCRIPT ERROR`s from its own line 1058 lambda
  (`get` on Nil) — unrelated to selection hotkeys.

## Limitations

- Idle workers on a `move` task are not treated as idle (strict `TASK_IDLE`).
- Shift+`.` replaces the selection; there is no additive "add all idle" mode.
- No continuous idle-worker loop toggle; the key is press-to-advance.
- No HUD button/count label was added here (UI-POLISH owns HUD files).
