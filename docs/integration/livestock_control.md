# Livestock Control (Moving Owned Sheep)

User request: "sahibi olduğumuz koyunları hareket ettiremiyoruz. onu düzelt."
Players can select their own live sheep (single click, Shift-click, box
selection) and right-click the ground to drive them to a destination. All
orders are server-authoritative: clients send `request_move_livestock` /
`request_stop_livestock`, and only the owning player may command a sheep.

## World API (`scripts/application/services/skirmish_world.gd`)

| Method | Behaviour |
|---|---|
| `request_move_livestock(player_id, sheep_ids, target) -> bool` | Orders owned live, uncarried sheep to walk to `target`. Rejects non-live/non-sheep/carried ids, neutral or foreign sheep, empty lists, non-finite and out-of-bounds targets. Atomic: any invalid/foreign sheep rejects the whole order without moving others. |
| `request_stop_livestock(player_id, sheep_ids) -> bool` | Stops owned sheep drive orders in place; stopped sheep graze at their current spot. Foreign sheep rejects with feedback. |
| `is_livestock_moving(sheep_entity_id) -> bool` | True while a live sheep has an active player drive order. |
| `get_owned_sheep_ids(player_id) -> Array[int]` | Sorted entity ids of live, uncarried sheep owned by the player. |
| `get_livestock_owner(sheep_entity_id) -> int` | Current owner (0 = wild/neutral, 0 for non-sheep / unknown ids). |
| `is_sheep_carried(sheep_entity_id)` / `get_carrying_worker_id(sheep_entity_id)` | Carry-state queries. |

### Validation and feedback

| Condition | Result |
|---|---|
| Neutral / enemy-owned sheep in list | `false`, feedback `"You can only move sheep your nation owns."` (error) |
| Destination outside playable bounds | `false`, feedback `"Move destination is outside the battlefield."` (error) |
| Non-finite target, empty list, match not live | `false` (no feedback) |
| Non-sheep node, carcass, carried sheep | `false` |
| Own live sheep | `true`; each sheep gets a formation slot around the resolved destination |

Feedback is emitted through `world.feedback` (server->client), not by the HUD
or input controller.

### Drive rules

- Move speed `LivestockRules.MOVE_SPEED = 2.2 m/s` (within the 2.0–2.5 m/s
  livestock readability band), arrival tolerance `0.18 m`.
- Destination and each slot are clamped into bounds (`RESOURCE_BOUNDS_INSET`)
  and resolved through `resolve_land_move_destination(xz, 0.35)` so targets
  inside stone/water/mountains/walls resolve to the nearest walkable edge.
- Slots use `_formation_offsets(count, MOVE_TARGET_SPACING = 1.05 m)` so a
  group spreads around the target instead of stacking.
- Per-tick movement (`_tick_livestock_movement`): each driven sheep walks
  toward its slot with `ResourceNodeEntity.advance_livestock_move`
  (dry ground, not mountain-blocked, not blocked by natural obstacles);
  moving pairs are separated to `MOVE_SEPARATION = 0.9 m` with a walkable
  check; a fully blocked sheep stalls out after `0.75 s`, drops its drive order
  and grazes in place (no spinning).
- On arrival the drive order clears and the landed position becomes the new
  grazing `home_position`, so sheep wander/graze around the ordered spot.
- Driving never changes ownership; ownership remains the 0.5 s nearest-nation
  tick (`CLAIM_RADIUS = 9.0 m`, `CLAIM_HYSTERESIS = 1.25 m`; carried sheep
  stick to the carrier; distressed sheep keep their owner).

## Selection & input (`SkirmishSelection`, `SkirmishInputController`)

- `SkirmishSelection.get_owned_sheep(player_id)` / `get_owned_sheep_ids(player_id)`
  return selected live, uncarried sheep owned by the local player (carcasses,
  carried and foreign sheep are excluded).
- Left-click own sheep selects it; Shift-click toggles; box-select adds own
  sheep in the rect (`SkirmishLivestockInput.owned_sheep_in_screen_rect`).
- Right-click ground with own sheep selected calls
  `request_move_livestock`. With sheep only selected the controller shows
  `"Moving sheep."`; with a mixed unit+sheep selection, units receive
  `request_move` and sheep receive `request_move_livestock`.
- `X` (`stop` command) calls `request_stop` for units and
  `request_stop_livestock` for sheep; feedback `"Units stopped."`.
- Right-clicking a live sheep is **not** a move order: plain right-click
  slaughters/gathers it, Ctrl+right-click carries it (see
  `docs/integration/sheep_slaughter_carry.md`).
- Older worlds without the livestock methods remain safe: sheep-only move
  emits `"Skirmish world is not ready."`; wild/neutral sheep are not
  commandable and cannot be selected as owned.

## Tests

- `tests/integration/test_livestock_control.gd` — 6/6 passed: single sheep
  drive + arrival + new home; two-sheep spacing/formation slots; validation &
  feedback (neutral/enemy/mixed/non-sheep/empty/NaN/out-of-bounds/carried/
  carcass/wrong player); destination inside stone/lake resolves to walkable
  edge; `request_stop_livestock` stops own sheep, rejects foreign/empty;
  selection filtering + input-controller ground move/stop/mixed selection.
- `tests/integration/test_sheep_domestication_world.gd` — 18/18 passed after
  making its ownership/stability/steal tests layout-independent (the generated
  map now spawns 8 sheep split across near/far bands; the tests place sheep in
  a controlled ring around the Town Centers and filter steal signals to the
  tracked sheep instead of assuming six camp-adjacent sheep).
- `tests/unit/test_livestock_rules.gd` — pure rules unchanged and passing.

```bash
SUITES="res://tests/integration/test_livestock_control.gd,res://tests/integration/test_sheep_domestication_world.gd,res://tests/unit/test_livestock_rules.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
```

## Limitations

- Sheep do not path-plan around large enclosures: driven sheep use local
  steering with stall-out after 0.75 s; they will stop at an obstacle edge
  rather than walking a long detour.
- A sheep ordered toward an unreachable pocket stops at the nearest resolved
  walkable point; it does not emit a `"No path"` message.
- Livestock drive has no formation facing/queueing beyond the fixed ring slots.
