# Sheep Slaughter vs. Carry (Separate Input Paths)

User request: "koyunları işçi taşıyabiliyor fakat kesemiyor. koyunu taşımak için
ayrı bir yol olsun." Right-clicking a live sheep with workers now slaughters it
(AoE2-style), while picking a sheep up to carry it moved to its own modifier +
action.

## Input contract (`project.godot`, `SkirmishInputController`)

| Input | Result |
|---|---|
| Plain right-click on live sheep with workers selected | `request_gather(worker_ids, sheep_id)` -> worker walks to the sheep and slaughters it (`TASK_GATHER`) |
| `carry_sheep` (default **Ctrl**) + right-click on live sheep | `request_carry_sheep(worker_ids, sheep_id)` -> nearest eligible worker walks over, picks the sheep up (`TASK_CARRY`) |
| `force_gather` (legacy action) + right-click | Still requests gather/slaughter; never carries |
| Right-click on sheep carcass | Always `request_gather` (butcher) |
| Right-click any other resource node | Always `request_gather` |
| Ground right-click with own sheep selected | `request_move_livestock` (see `livestock_control.md`) |

- `project.godot` registers `carry_sheep` bound to Ctrl (`physical_keycode
  4194326`) alongside the existing legacy `force_gather` action.
- Precedence in `SkirmishInputController.handle_command`: `carry_sheep`
  pressed **and** world exposes `request_carry_sheep` -> carry; otherwise
  gather/slaughter. If a world has no `request_carry_sheep`, Ctrl+click falls
  back to gather so older/stub worlds keep working.
- Helpers live in `scripts/presentation/skirmish/skirmish_livestock_input.gd`
  (`is_live_sheep`, `is_carry_modifier_pressed`, `request_carry_sheep`,
  `request_move_livestock`, `owned_sheep_in_screen_rect`).
- Controller feedback on accepted requests:
  - gather/slaughter: `"Workers sent to gather Sheep."`
  - carry: `"Workers sent to carry the sheep."`
- World rejections still come from `world.feedback`; the controller shows no
  false success when the world returns `false` (e.g. hostile-owned sheep).

## World rules (`SkirmishWorld` + `LivestockRules`)

- `request_gather(player_id, worker_ids, node_entity_id)` accepts a live sheep:
  - neutral sheep (owner 0) or friendly/own sheep are allowed
    (`LivestockRules.can_slaughter_gather`);
  - hostile-owned sheep are rejected with feedback
    `"That sheep belongs to another nation."`;
  - worker-only (naval ships cannot slaughter land sheep);
  - workers repeat chop/slaughter strikes (`apply_harvest_work`), the sheep
    becomes `carcass`, alerts/flees during the first strikes, and then yields
    food when butchered.
- `request_carry_sheep(player_id, worker_ids, sheep_entity_id)`:
  - picks the nearest eligible own worker (worker, alive, not naval);
  - neutral or friendly live, uncarried, untargeted sheep only;
  - hostile sheep -> `false` + `"That sheep belongs to another nation."`;
  - a carrying worker drops its current sheep before taking a new one;
  - carry speed multiplier `0.8`, pickup distance `1.35 m`, drop distance
    `1.05 m`, drop arrival `0.6 m`; the carried sheep leaves world resource
    lists, syncs to the carrier each tick, and is dropped at the carrier's
    facing offset on arrival, stop, retask or death;
  - carried sheep are claimed by the carrier's owner and never block movement.
- Own live sheep remain protected from `request_attack`; hostile-owned live
  sheep are attackable. Carcasses are always gather targets.

## Tests

- `tests/integration/test_sheep_domestication_world.gd` — 18/18 passed:
  - `test_carry_sheep_action_and_input_routing`: `carry_sheep` action exists
    and defaults to Ctrl, `force_gather` remains, plain right-click -> gather,
    Ctrl+right-click -> carry, legacy `force_gather` -> gather, carcass/tree ->
    gather, legacy world without `request_carry_sheep` falls back to gather.
  - `test_right_click_slaughters_live_sheep_and_carry_modifier_carries`:
    real-world controller routing (plain -> `TASK_GATHER`, Ctrl -> `TASK_CARRY`
    targeting the sheep, hostile carry rejected with world feedback, carcass
    right-click -> gather/butcher).
  - Existing carry/ownership/hostility/death-drop tests pass unchanged.
- `tests/unit/test_livestock_rules.gd` covers `can_carry`,
  `can_slaughter_gather`, drop positions and movement tuning.

```bash
SUITES="res://tests/integration/test_sheep_domestication_world.gd,res://tests/unit/test_livestock_rules.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
```

## Limitations

- The carry modifier is a fixed Ctrl default; rebinding uses the normal input
  map (`carry_sheep` action).
- Slaughters and carries are single-target orders; box-selecting sheep cannot
  batch-slaugther them with one click (use the normal right-click on each
  animal).
- Only one sheep can be carried per worker at a time.
