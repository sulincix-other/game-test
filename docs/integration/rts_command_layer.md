# Integration guide — core RTS command layer (P0-03)

Status: **pure domain prep landed; world/input/HUD/network wiring completed in
`docs/integration/command_layer.md`** (2026-12-28).
The world/input/HUD files are owned by in-flight agents (see
`docs/integration/rts_gap_notes.md`), so this batch added renderer-free modules and tests
only. Contract anchors: `docs/RTS_GAP_CHECKLIST.md` P0-03,
`docs/STANCE_AND_RALLY_CONTRACT.md` (rally + stances), and
`docs/VISION_FOG_AUTO_ATTACK_CONTRACT.md` (hidden-target rules).

## 1. What landed

| File | Role |
|---|---|
| `scripts/domain/commands/order_queue.gd` (`OrderQueue`) | per-unit bounded queue, Shift/normal semantics, validation, JSON/ENet-safe encode/decode |
| `scripts/domain/commands/order_rules.gd` (`OrderRules`) | pure attack-move decision (acquire/leash/resume/arrive), rally position validation + formation rally slots + arrival check |
| `tests/unit/test_order_queue.gd` | 6 tests (queue semantics, full/invalid, copies, JSON round-trip, malformed payloads) |
| `tests/unit/test_order_rules.gd` | 8 tests (leash, candidate filters/ties, decisions, arrival/invalid, rally validation/slots/arrival) |

`OrderRules` delegates to existing modules on purpose: `AutoAttackRules.planar_distance` /
`get_leash_radius` for range math and `FormationRules.compute_slots` for slot offsets. No
second formation solver or range helper was added. `StanceController` stays the owner of
stance/retaliation state; the command layer only decides where a queued order sends a unit.

## 2. API contracts (pure, deterministic, no scene lookups)

### `OrderQueue`
- Known order types: `move, attack, attack_move, stop, gather, deliver, build, repair,
  patrol, defend, follow, retreat, hold` (also `OrderQueue.KNOWN_TYPES`).
- Canonical order dict: `type: StringName`, optional `target_id: int > 0`,
  `position: finite Vector3`, `formation: non-empty StringName` (<= 32 chars). Unknown
  fields are dropped; invalid values reject the whole order with no state change.
- Normal (non-Shift) order: `replace_with(order)` / `submit_order(order, false)` clears
  the queue and inserts the new order (`&"replaced"`).
- Shift order: `append(order)` / `submit_order(order, true)` appends; a full queue
  returns `&"full"` and never evicts existing entries. `insert_at_front(order)` adds a
  priority order without clearing.
- `peek()`, `pop_next()`, `cancel_last()`, `remove_at(index)`, `get_entries()`,
  `duplicate_queue()`, `clear()` return defensive copies.
- Bounds: default length 16, hard cap 32 (constructor clamps).
- Wire format: `to_dict()` -> `{"max_length": int, "entries": [{type: String,
  target_id?: int, position?: [x,y,z], formation?: String}]}`; `from_dict()` accepts
  JSON-decoded floats, skips invalid entries, drops overflow, clamps `max_length`.

### `OrderRules`
- `select_attack_move_target(unit_position, candidates, radius = 8.0, exclude_id = 0) -> int`:
  nearest candidate with `hostile`, `visible`, `targetable`, `alive` (default true) and a
  finite `position` inside the radius (planar XZ). Ties break on the smaller `entity_id`.
  Hidden/allied/dead/untargetable/malformed candidates are ignored.
- `decide_attack_move(unit_position, destination, candidates, target_id = 0,
  target_position = Vector3.ZERO, target_valid = false, acquire_anchor = Vector3.INF,
  acquisition_radius = 8.0, arrival_distance = 0.35, leash_radius = -1.0) -> Dictionary`:
  returns `{action, target_id, destination, reason}`.
  - `action`: `&"attack"`, `&"move"`, `&"arrived"` or `&"idle"` (invalid input).
  - Existing target is kept only while `target_valid`, position finite and target within
    leash (1.5x acquisition radius unless overridden) of `acquire_anchor` (pass
    `Vector3.INF` to measure from the current unit position). Otherwise acquire a new
    target inside the acquisition radius, else resume toward `destination`
    (`reason`: `&"current_target"`, `&"acquired"`, `&"resume_move"`,
    `&"move_to_destination"`, `&"arrived"`, `&"invalid"`).
- `is_valid_rally_position(position, bounds: Rect2, inset = 0.0) -> bool`: finite XZ inside
  `bounds.grow(-inset)` (`Rect2.has_point` semantics: min edge inclusive, max edge
  exclusive).
- `get_rally_slots(rally_position, unit_count, bounds, formation = &"line",
  facing = Vector3.FORWARD, spacing = -1.0, inset = 0.0) -> Array[Vector3]`: offsets from
  `FormationRules.compute_slots`, clamped into the inset bounds; Y preserved from the
  rally point. Returns `[]` for invalid input.
- `is_at_rally(unit_position, rally_position, arrival_distance = 0.35) -> bool`.
- Effective defaults come from `CombatStanceRules.DEFAULT_AGGRO_RADIUS` /
  `DEFAULT_ARRIVAL_DISTANCE` and `AutoAttackRules.get_leash_radius`.

## 3. World wiring sketch (`skirmish_world.gd`, later pass)

```gdscript
var _order_queues: Dictionary = {}  # unit entity_id -> OrderQueue
var _attack_move_state: Dictionary = {}  # unit entity_id -> {destination, anchor, target_id}
var _rally_points: Dictionary = {}  # building entity_id -> Vector3

func request_attack_move(player_id: int, unit_ids: Array[int], position: Vector3) -> bool:
	if not _is_match_live() or player_id not in [PLAYER_ID, ENEMY_ID]:
		return false
	if not position.is_finite() or not OrderRules.is_valid_rally_position(position, get_bounds()):
		return false
	var ids: Array[int] = _owned_alive_unit_ids(player_id, unit_ids)  # server-side filter
	if ids.is_empty():
		return false
	for entity_id: int in ids:
		var unit: SkirmishUnitEntity = get_unit_by_id(entity_id)
		var queue: OrderQueue = _queue_for(unit)
		queue.replace_with({"type": OrderQueue.ORDER_ATTACK_MOVE, "position": position})
		_execute_next_order(unit)  # sets TASK_ATTACK_MOVE + _attack_move_state[entity_id]
	return true
```

- `request_queue_order(player_id, unit_ids, order: Dictionary, shift_append: bool)`:
  normalize with `OrderQueue.normalize_order`; reject hidden/foreign target ids and
  positions outside `get_bounds()`; use `queue.submit_order(order, shift_append)`; a
  `&"replaced"` result executes immediately, `&"appended"` only queues; `&"full"` /
  `&"invalid"` emit `feedback(..., true)` and change nothing.
- `request_stop(player_id, unit_ids)` must call `queue.clear()`, clear
  `_attack_move_state`, then the existing `unit.order_stop()`.
- Attack-move tick (soldiers only; workers keep worker priority): build
  `candidates` from living enemy units/buildings via visibility (`fog_of_war_enabled`)
  and `is_entity_visible_for_player(player_id, enemy)`; call `decide_attack_move` with the
  stored anchor; `&"attack"` -> keep `TASK_ATTACK` on `target_id` and retain
  `destination`; `&"move"` -> move toward `destination`; `&"arrived"` -> pop the queue
  and execute the next order (or idle).
- Order completion (`TASK_MOVE`/`TASK_ATTACK` finish): pop the next queued order and
  execute it; clear the unit's queue on death in `_on_unit_died`.
- Rally: `request_set_rally_point(player_id, building_id, position)` validates via
  `OrderRules.is_valid_rally_position(position, get_bounds(), MOVE_BOUNDS_INSET)` and
  ownership (match live -> building alive/owned -> position), stores a grounded point and
  emits feedback; `get_rally_slots` is optional when several units pop from one building.
  On spawn (`_spawn_unit` / `_tick_production`), if the source building has a rally
  point, call `unit.order_move(rally_position)` for soldiers; for workers with a rally to
  a resource node, reuse the existing gather request path instead of inventing a new task.
  Clear the rally entry in `_on_building_died`.
- Rate limiting: count requests per peer/player per tick (same pattern as existing
  command endpoints) before mutating queues; reject stale/duplicate request ids in P0-05.

## 4. Input wiring sketch (`skirmish_input_controller.gd`)

- `Input.is_action_pressed("queue_order")` (Shift) is already mapped in
  `project.godot`; pass `shift_append` into `request_move` / `request_attack` /
  `request_attack_move` and send `{"type": &"move", "position": pos}` etc.
- `attack_move` action (`R`): enter a one-shot targeting mode (same pattern as build
  mode); left-click ground -> `_world.request_attack_move(player_id, selected_ids, pos)`;
  right-click/Escape cancels.
- Rally: with one own building selected, right-click ground/resource ->
  `_world.request_set_rally_point(...)`; keep existing worker/soldier move behavior.

## 5. HUD wiring sketch (`skirmish_hud.gd` / `skirmish_command_menu.gd`)

- Queue strip: read `world.get_unit_order_queue(unit_id)` (new getter returning
  `get_entries()`), show up to 5 icons/labels, `cancel_last` via
  `world.request_cancel_last_order(player_id, unit_id)`; hidden when empty.
- Attack-move button + `attack_move` hint; disabled reason when no own combat unit is
  selected. Rally feedback reuses the existing `feedback` signal.

## 5b. P1-07 prep: `ControlGroups`

`scripts/domain/commands/control_groups.gd` (`ControlGroups`) is a pure helper for one
player's groups 1–5 (`tests/unit/test_control_groups.gd`): `assign` (Ctrl+digit; rejects
empty/invalid), `add_units` / `remove_units` (Shift toggle, capped at 64 ids),
`recall` (defensive copy), `get_alive_members` (prunes dead/vision-lost ids and erases
empty groups), `clear_group` / `clear_all`, `is_double_tap(last_time, now, window)`
(0.35 s default for recall-then-center), and JSON-safe `to_dict` / `from_dict`.
Wiring into `SkirmishInputController`, `SkirmishSelection`, camera focus and HUD alerts
(idle-worker cycle, under-attack pings) is still pending under P1-07.

## 6. Validation

```bash
SUITES="res://tests/unit/test_order_queue.gd,res://tests/unit/test_order_rules.gd,res://tests/unit/test_formation_rules.gd,res://tests/unit/test_auto_attack_rules.gd" \
  timeout 240 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script /tmp/opencode/run_suite.gd
```
