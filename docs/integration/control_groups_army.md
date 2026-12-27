# Control groups and select-all-army hotkeys (P1-07)

Presentation-only selection hotkeys for the local player. Groups store entity
**ids** in the client-side `SkirmishInputController` only; nothing is sent to the
world or network, and no gameplay rule is affected. A recall re-validates ids
against the world's public `get_units(player_id)` / `get_buildings(player_id)`
before touching `SkirmishSelection`.

## Key bindings

| InputMap action | Binding | Meaning |
|---|---|---|
| `group_1`..`group_5` (existing, physical 1..5) | `1`..`5` | replace selection with own living members of group N, feedback |
| same | `Shift`+`1`..`5` | additively add group N members to the current selection (no camera move, untracked by double-tap) |
| same | `Ctrl`+`1`..`5` (`Cmd` via meta also accepted) | assign current selected own entities to group N (replace) |
| same | `Ctrl+Shift`+`1`..`5` | append current selected own entities to group N |
| same | same digit twice within 0.35 s (plain recall) | recall + center camera on the recalled group centroid via existing `focus_selection()` |
| `select_all_army` (new) | `F2` | select all own living non-worker units (hero included) |
| `select_all_army` | `Ctrl`+`A` | same; the A event is stored with `ctrl_pressed=true` so plain `A` stays `camera_pan_left` |
| `select_all_army` | `Shift`+`F2` / `Ctrl+Shift`+`A` | additive: add all soldiers to the current selection |

The existing `group_N` action events do not restrict modifiers, so Godot matches
`1`, `Shift+1`, `Ctrl+1` and `Ctrl+Shift+1` to the same action; the controller
inspects modifiers itself (`SkirmishSelectionHotkeys.plan_hotkey`). `Alt+digit`
is ignored. Echo and release events are ignored; `Alt`/typing guards come from
`_unhandled_input` only (GUI/LineEdit consumption wins) and `_commands_enabled`
(pause, settings, hero mode, match over). All hotkeys emit through the existing
`SkirmishInputController.feedback(message, is_error)` signal.

## Behavior and messages

- Assign (`Ctrl+N`, own units and buildings, selection order, `ControlGroups`
  caps at 64 ids, duplicates/non-positive ids dropped): `"Group N assigned (K units)."`
  (`"1 unit"` singular). Empty selection: error `"Nothing selected to assign."`,
  group unchanged, no group created.
- Append (`Ctrl+Shift+N`): `"Group N updated (K units)."`; empty selection:
  error `"Nothing selected to assign."`.
- Recall (`N`): prunes ids that are not living, selectable, own units/buildings
  (`ControlGroups.get_alive_members`, stored back, emptied group erased), then
  `select_many(entities, false)`; feedback `"Group N selected (K units)."`.
  Empty or fully dead/unknown group: error `"Group N is empty."`, selection and
  camera unchanged, double-tap tracking cleared.
- Additive recall (`Shift+N`): same prune, `select_many(entities, true)`,
  feedback `"Group N added (K units)."`, camera never moves, tap is not tracked.
- Double-tap: plain recall of the same group within `ControlGroups.DOUBLE_TAP_WINDOW_SECONDS`
  (0.35 s, `Time.get_ticks_msec()` clock) calls `focus_selection()` after
  selecting; a recall of another group or a failed recall breaks the chain.
- All army (`F2` / `Ctrl+A`): selects own living, selectable units from
  `world.get_units(player_id)` where `is_worker()` is false (hero included,
  workers/dead/enemies excluded); sorted ids; feedback `"Selected N soldiers."`.
  None: error `"No soldiers to select."`, selection/camera unchanged. Additive
  variants append to the current selection. Camera never moves.
- Groups survive selection changes and persist for the controller/scene
  lifetime; they are not saved or replicated.

## Pure helper API (`SkirmishSelectionHotkeys`)

- Groups: `assign_group`, `add_units_to_group`, `remove_units_from_group`,
  `get_group_ids`, `get_group_count`, `get_groups`, `prune_group`,
  `recall_group(group, living_own_ids, now, track_double_tap=true) -> {ok, ids,
  count, double_tap}`. Storage/validation delegates to `ControlGroups`.
- Messages: `group_store_message`, `group_recall_message`, `group_empty_message`,
  `MSG_NOTHING_TO_ASSIGN`, `soldiers_message`, `MSG_NO_SOLDIERS`.
- Army / entities: `is_soldier`, `collect_army_ids`, `filter_own_units`,
  `entities_with_ids`, `find_entity`, `own_entities_by_id`.
- Input classification: `plan_hotkey(event) -> {kind, group, additive, ctrl}`
  where kind is `idle_next | idle_all | army | army_echo | group_assign |
  group_add | group_recall | ""`; `group_for_event`, `event_has_ctrl`,
  `event_has_shift`, `event_has_alt`, `GROUP_ACTIONS`.

## Controller API (`SkirmishInputController`)

| Method | Notes |
|---|---|
| `assign_control_group(group) -> bool` | Ctrl+N; false when disabled/invalid/empty selection |
| `add_to_control_group(group) -> bool` | Ctrl+Shift+N |
| `recall_control_group(group, additive=false) -> bool` | N / Shift+N; prunes, selects, feedback, double-tap focus |
| `get_control_group_ids(group) -> Array[int]` | copy; raw stored ids (pruned on next recall) |
| `get_control_group_count(group) -> int` | stored id count |
| `select_all_army(additive=false) -> bool` | F2 / Ctrl+A |
| `select_next_idle_worker()`, `select_all_idle_workers()`, `get_idle_worker_ids()`, `get_idle_worker_count()`, `get_idle_cycle_index()` | see `idle_worker_selection.md` |

## Optional HUD group-strip snippet (UI-POLISH / lead; HUD not edited here)

```gdscript
for slot: int in range(1, 6):
	var count: int = _input_controller.get_control_group_count(slot)
	_group_buttons[slot - 1].text = "%d" % slot
	_group_buttons[slot - 1].disabled = count == 0
	_group_buttons[slot - 1].tooltip_text = "Group %d (%d)" % [slot, count]
	_group_buttons[slot - 1].pressed.connect(func() -> void:
		if _input_controller != null:
			_input_controller.recall_control_group(slot)
	)
```

No `skirmish_match.gd` edit is required: the controller is a child node of the
match and receives `_unhandled_input` actions directly; `group_1..5` and
`select_all_army` exist in `project.godot`. If the HUD should call the match
instead, a pass-through would be `func recall_control_group(group: int) -> bool:
return _input_controller != null and _input_controller.recall_control_group(group)`.

## Files

- `project.godot` — InputMap action `select_all_army` (`F2`, `Ctrl+A`).
- `scripts/presentation/skirmish/skirmish_selection_hotkeys.gd` — new pure
  helper (groups, army, idle cycle, `plan_hotkey`).
- `scripts/presentation/skirmish/skirmish_picking.gd` — new pure helper holding
  picking/projection code moved out of the controller (keeps it <= 1000 lines).
- `scripts/presentation/skirmish/skirmish_input_controller.gd` — 993 lines:
  `_handle_selection_hotkey` glue + public API above.
- `tests/unit/test_selection_hotkeys.gd`, `tests/unit/test_idle_worker_selection.gd`
  — pure helper unit tests (groups assign/replace/add/remove/recall/prune,
  double-tap window, army/hero/worker/dead filters, deterministic order).
- `tests/integration/test_control_groups_army.gd`,
  `tests/integration/test_idle_worker_key.gd` — real `SkirmishMatch` scenes.
- `tests/unit/test_input_map.gd` — `select_idle_worker` and `select_all_army`
  bindings, plus plain `A` stays `camera_pan_left` only.
- `docs/integration/idle_worker_selection.md`, this file.

## Exact test commands and results

Runner: `SUITES="..." timeout 280 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd`

- Import: `timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import` -> exit 0.
- `SUITES="res://tests/unit/test_input_map.gd,res://tests/unit/test_idle_worker_selection.gd,res://tests/unit/test_selection_hotkeys.gd,res://tests/unit/test_control_groups.gd,res://tests/integration/test_idle_worker_key.gd,res://tests/integration/test_control_groups_army.gd"` -> `SUITES: 23 tests, 0 failed`, no SCRIPT ERROR.
- `SUITES="res://tests/unit/test_settings_menu.gd,res://tests/unit/test_fog_of_war_presentation.gd,res://tests/unit/test_pause_menu.gd,res://tests/integration/test_context_cursor.gd,res://tests/integration/test_hero_mode.gd,res://tests/integration/test_wall_line_match.gd,res://tests/integration/test_rally_and_delivery_match.gd"` -> `SUITES: 40 tests, 0 failed`, no SCRIPT ERROR.
- `tests/integration/test_skirmish_match.gd` (external in-flight state): `test_focus_selection_space_action_hud_button_and_double_click` passes; 18 unrelated tests fail on HUD tile widths/layout, balance costs, population caps, building placement (`blocked` vs `out_of_bounds`) and training panel expectations, with 153 `SCRIPT ERROR`s from its own line 1058 lambda (`get` on Nil). Not caused by these hotkeys or the picking move (picking/double-click/focus path passes).
- Hygiene `SUITES="res://tests/unit/test_code_hygiene.gd"` (run last): 3 of 4 pass
  (typed public APIs, discoverable scripts, no debug/unfinished markers); the
  size-budget test fails only on external in-flight files
  `res://scripts/networking/dedicated/dedicated_server_bridge.gd: 1001 lines` and
  `res://scripts/networking/dedicated/room_registry.gd: 1001 lines`
  (SKIRMISH-NET); all files added/changed here are within budget
  (`skirmish_input_controller.gd` is 993 lines).

## Limitations

- Groups are local presentation state: not networked, not saved, lost on
  restart/reload; no UI group strip exists yet (snippet above).
- Recall prunes non-own/dead ids using `get_units` + `get_buildings`; a
  converted or destroyed entity cannot be recalled.
- Double-tap uses the real-time clock (`Time.get_ticks_msec()`), so an extremely
  slow frame between taps can exceed the 0.35 s window.
- `Ctrl+A` also matches the existing polled `camera_pan_left` action while held;
  the controller calls `Input.action_release(&"camera_pan_left")` on Ctrl+A press
  and echo to stop panning. `RtsCameraController` (owned by HERO-CAM/CURSOR) still
  polls `camera_pan_left` with modifier-insensitive matching, so this release is
  the mitigation; a camera-rig exact-match poll would be the cleaner long-term fix.
- Additive `Shift+digit` / `Shift+F2` / `Ctrl+Shift+A` keep any inspected
  non-own entity already in the selection (same as existing additive box select).
