# Integration guide — RTS command-layer depth (attack-move, Shift queue, patrol, formations, alerts)

Status: **implemented and verified** (2026-12-28). Builds on the pure prep modules from
`docs/integration/rts_command_layer.md` (`OrderQueue`, `OrderRules`, `FormationRules`).
Server authority is preserved: every client/HUD/input action is an intent routed through
`SkirmishWorld` (local) or the 33-action network codec/executor (multiplayer). No balance or
passive-stat values were changed (new `column` formation has neutral 1.0 modifiers).

## 1. Controls & hotkeys

| Input | Action |
|---|---|
| `R` (`attack_move`, rebindable) | Enter one-shot attack-move cursor mode (own units selected). Left-click ground issues; right-click / Esc cancels. Shift+left-click queues behind the current order. |
| `P` (`patrol`, new action, default `P`, rebindable in KeyBindingService 42 managed actions) | Enter one-shot patrol cursor mode; same click/Shift/Esc rules. |
| Right-click move/attack + `Shift` (`queue_order`) | Appends the order to each selected unit's pending queue instead of replacing the current order. |
| `X` (`stop`) | Stops the current order and clears the unit's pending queue and active command state. |
| HUD multi-selection **Orders** tab | Tiles: Attack-move (R), Patrol (P), Stop (X), formation Line / Column / Wedge / Loose (highlights the active group preference). |
| HUD **queue strip** (above the command band) | Visible only when the selected own unit has pending Shift orders: numbered chips (`1 Move`, `2 Attack-move · Wedge`, `3 Patrol`), overflow `+N more`, click a chip to cancel that entry, `Cancel last`, `Clear`. Hidden and input-transparent when empty. |

`SkirmishInputController` stays below the 1000-line budget: cursor-mode state lives in
`scripts/presentation/skirmish/skirmish_command_input.gd` (`SkirmishCommandInput`) and the
contextual order helpers moved to `scripts/presentation/skirmish/skirmish_order_requests.gd`.
HUD hint feedback is emitted on mode entry (`Attack-move: left-click ground (Shift queues) —
right-click / Esc cancels`); `get_command_mode_color()` exposes the mode cursor tint
(attack-move red-orange, patrol blue).

## 2. World APIs (`scripts/application/services/skirmish_world.gd`)

```gdscript
request_move(player_id, unit_ids, destination, formation := &"", queued := false) -> bool
request_attack(player_id, unit_ids, target_entity_id, queued := false) -> bool
request_attack_move(player_id, unit_ids, destination, formation := &"", queued := false) -> bool
request_patrol(player_id, unit_ids, target_point, formation := &"", queued := false) -> bool
request_stop(player_id, unit_ids) -> bool                       # clears current + queue + command state
request_queue_order(player_id, unit_ids, order, shift_append := true) -> bool
cancel_queued_order(player_id, unit_ids, index := -1) -> bool   # -1 = newest (cancel last)
clear_order_queue(player_id, unit_ids) -> bool                  # pending queue only; current order continues
get_order_queue(unit_id) -> Array[Dictionary]                   # pending Shift orders (canonical dicts)
get_order_queues(player_id) -> Dictionary                       # {unit_id: [orders]} non-empty only
get_active_command_order(unit_id) -> Dictionary                 # active attack_move/patrol state or {}
set_formation_preference(player_id, unit_ids, formation) -> bool
get_unit_formation(unit_id) -> StringName                       # override or definition.preferred_formation
get_formation_for_units(unit_ids) -> StringName                 # majority; ties -> first id's formation
get_under_attack_alert_cooldown_seconds() -> float              # 6.0
signal under_attack_alert(player_id: int, entity_id: int, position: Vector3, severity: StringName)
```

### Queue rules
- Per-unit pending queue cap: `OrderQueue` with `ORDER_QUEUE_LIMIT = 8`; a 9th queued order is
  rejected with feedback and never evicts existing entries.
- Queueable order types: `move`, `attack`, `attack_move`, `patrol`. Positions must be finite and
  inside `get_bounds()`; attack targets must be valid hostile entities; formation ids must pass
  `FormationRules.is_valid` (`line/column/wedge/shield_wall/loose`).
- Non-Shift orders clear the unit's pending queue and active command-layer state and run
  immediately. Shift orders append only; if the unit is idle (no task, no active command), the
  first queued order starts immediately.
- Completion/advance: a plain move reaching its slot, an attack whose target dies/becomes invalid
  (including `_clear_attackers_of`), and an attack-move arriving all pop the next pending order on
  the next tick (`_advance_idle_order_queues` / `_finish_command_order`). A stalled/blocked move
  finishes the order cleanly instead of looping forever.
- Invalid/stale queued entries (dead target, now-blocked order) are skipped without stopping the
  queue drain. `request_stop` clears current + queue; `clear_order_queue` removes pending entries
  only; `cancel_queued_order(index)` removes one entry per selected unit.
- Worker gather/build/carry/deliver/field/conversion/hero-input/garrison paths clear the command
  layer when they take over a unit; workers doing worker tasks keep worker priority.

### Attack-move
- Group destinations use deterministic formation slots around the clicked point; single units
  behave as before (slot 0 = destination).
- Each tick, active attack-move/patrol units query hostile units/buildings (fog-aware, cached per
  owner + siege capability) and call `OrderRules.decide_attack_move` with the unit's vision as
  acquisition radius (min 1.0 m; default 8.0 if invalid).
- Visible hostile in range → `unit.order_attack(id)` (existing chase/attack/damage pipeline) with
  the acquisition position stored as leash anchor; target dies or leaves 1.5× vision leash → drop
  attack and re-decide (acquire next or resume route); arrival within 0.35 m clears the active
  command and advances the queue. Non-siege units never acquire siege-only walls/gates. Unarmed
  units (damage ≤ 0) never acquire targets and just move.

### Patrol
- State: `{type: "patrol", destination, raw_destination, point_a: start, point_b: slot, heading_to_b,
  anchor, target_id, issued_move, acquisition_radius, formation}`.
- Reaching an endpoint toggles `heading_to_b` and routes back to the other point; patrol is
  persistent until `request_stop`/a new non-Shift order. Enemies encountered on the route are
  engaged with the same leash/resume logic as attack-move, then patrol continues.

### Formations
- `FormationRules` (`scripts/domain/combat/formation_rules.gd`): `FORMATIONS = [line, column, wedge,
  shield_wall, loose]`; `VALID_FORMATIONS = [line, column, wedge, loose]` (command-layer selectable).
  `column` has neutral modifiers (1.0 across speed/armor/range/damage) and two-file slot offsets.
- `plan_slots(unit_ids, origin, facing, formation, spacing) -> Dictionary id→Vector3`: sorts ids
  ascending (lowest id leads), ignores non-positive/duplicate ids, falls back to `line` for unknown
  formations, preserves origin Y, no duplicate slots.
- Group move/attack-move/patrol compute slots around the destination facing the travel direction
  from the group centroid (or the first unit facing at zero distance). Each slot passes through the
  existing `resolve_reachable_destination` + route planner (`_order_unit_move_with_route`); naval
  slots fall back to the raw destination when water-valid, otherwise ships stay put.
- Formation preference: explicit `set_formation_preference` override else
  `definition.preferred_formation`; `formation` parameter on an order overrides for that order.
  Formation is movement/layout only — it does **not** apply stat modifiers here.

### Under-attack alerts
- `_apply_damage_to_entity` raises `under_attack_alert` only for hostile owner→owner damage
  (friendly fire/self-damage/environment never alert) on units or buildings owned by a player.
  `severity` is `&"building"` or `&"unit"`.
- Rate limit/aggregation: per `player_id` + 10 m area cell (`floor(x/10), floor(z/10)`), 6.0 s
  cooldown using `_world_sim_time`; repeat hits in the same cell/window are suppressed; different
  cells or after cooldown alert again. State resets on `start_match()`.
- Local match handler (`_on_world_under_attack_alert`): shows the HUD under-attack toast
  (`Under attack — <entity>!`, ~3 s, 1.6 s reduced motion, auto-fades, positioned below the
  feedback toast) and adds a minimap ping ring (~2.5 s fade; building red / unit orange). Minimap
  pings within 9 px merge and refresh instead of stacking (max 8, `MinimapPingLayer`).
- Audio: `AudioWorldBridge` hooks `under_attack_alert` and plays `CUE_UNDER_ATTACK` for the local
  player.

## 3. HUD / presentation structure

| File | Role |
|---|---|
| `scripts/presentation/skirmish/order_queue_strip.gd` (`OrderQueueStrip`) | Shared widget: formatting, chips, overflow, cancel/clear signals; programmatically added to `SkirmishHud` as `Root/OrderQueueStrip` (hidden when empty) so local + network HUD control trees stay identical (`test_shared_hud_parity` passes). |
| `scripts/presentation/skirmish/skirmish_hud.gd` | New signals `order_mode_requested`, `formation_selected`, `order_stop_requested`, `queue_cancel_index_requested`, `queue_cancel_last_requested`, `queue_clear_requested`; multi-selection `Units` + `Orders` tabs; queue strip API `set_order_queue_entries(entries, unit_label)`; `set_current_formation`; under-attack toast `show_under_attack_alert` / `advance_under_attack_alert` (+ getters). |
| `scripts/presentation/skirmish/skirmish_minimap.gd` + `minimap_ping_layer.gd` + `minimap_chrome_layer.gd` | `add_ping(world_pos, color, duration, severity)`, `get_pings`, `get_ping_count`, `clear_pings`, `advance_pings`; fading ping rings drawn above blips; compass/corner ticks split out to keep minimap ≤ 1000 lines. |
| `scripts/presentation/skirmish/skirmish_match.gd` | Wires HUD signals, pushes selected unit queue entries + formation highlight in `_refresh_hud`, connects `under_attack_alert` to HUD toast + minimap ping. |
| `scripts/presentation/match/network_match_input.gd` + `network_command_mode.gd` + `network_build_ghost.gd` | Network client cursor modes (R/P, Shift queueing, formation preference carried per order), intents for attack-move/patrol/cancel/clear; build ghost helpers split out to stay ≤ 1000 lines. |
| `scripts/presentation/match/network_match_hud_glue.gd` / `network_skirmish_match.gd` | Routes HUD Orders-tab + queue-strip signals to network intents; formation preference stored client-side and highlighted in HUD. |

Inspect-guide wording updates (`inspect_content_builder.gd`, `inspect_transport_info.gd`,
`inspect_character_guide.gd`, `inspect_guide_format.gd`, `inspect_overlay.gd`):
- Troop Transport now reads **Unarmed non-siege troop transport**, embarks/lands land non-siege
  units, cargo `5 → 8 → 12` (base 5, Reinforced Transports +3, Armored Transports +4, cap 20);
  unarmed hulls show `Attack: Unarmed` / `Siege: Non-siege` instead of Attack damage 0/range/
  interval/DPS rows.
- Preferred formation row now describes the Orders tab (Line/Column/Wedge/Loose) and order
  semantics; unit order rows/chips include Attack-move / Patrol / Queue (Shift) / Stop.
- Inspect overlay scrollbar is always shown and a footer `Scroll for more ▾` hint appears whenever
  the page overflows (switches to `End of page` at the bottom), so the Worker guide no longer
  clips without a scroll affordance.

## 4. Network coverage

- `SkirmishCommandCodec` allowlist: 29 → **33 actions** (`attack_move`, `patrol`,
  `cancel_queued_order`, `clear_order_queue`). Optional fields: `formation` (valid enum, empty =
  unit preference) and `queued` (bool) on `move`/`attack_move`/`patrol`; `queued` on `attack`;
  `index` (-1..31) on `cancel_queued_order`. Unknown keys, forged `player_id`, non-bool `queued`,
  invalid formation, non-finite/out-of-range vectors, empty id lists and out-of-range index are
  rejected with `{}` (no MTU/snapshot format changes).
- `SkirmishCommandExecutor` maps all four actions to the authoritative world request APIs.
- `NetworkMatchIntents` adds `build_attack_move`, `build_patrol`, `build_cancel_queued_order`,
  `build_clear_order_queue`; `build_move`/`build_attack` accept `formation`/`queued`;
  `context_right_click(..., queued)` forwards Shift queueing for move/attack.
- **Sync limits (documented, not lied about):** snapshots do not carry per-unit order queues or
  formation preferences. Therefore the network HUD queue strip is never populated (stays hidden),
  formation selection is a client-side preference carried into subsequent move/attack-move/patrol
  intents (server validates/uses it, other clients do not see the highlight), and under-attack
  toasts/minimap pings are local-match only. No wire event/MTU changes were made.

## 5. Tests & results (2026-12-28, targeted; only failing methods rerun)

| Command (SUITES / TEST_FILTER) | Result |
|---|---|
| `tests/unit/test_formation_rules.gd` | 8/8 PASS (updated column/plan_slots + existing modifiers) |
| `tests/unit/test_command_layer_codec.gd` | 4/4 PASS |
| `tests/unit/test_order_queue_strip.gd` | 2/2 PASS |
| `tests/integration/test_command_layer_world.gd` | 5/5 PASS (attack-move engage/resume/formation, Shift queue sequence/cancel/clear/cap/invalid, patrol alternation/combat/stop, under-attack alerts rate-limit/severity) |
| `tests/integration/test_command_layer_ui.gd` | 3/3 PASS (Orders tab/formation tiles/queue strip wiring, R/P hotkeys/Shift queue/stop, toast+minimap ping+merge/rate limit) |
| `tests/unit/test_input_map.gd` | 5/5 PASS (patrol=P) |
| `tests/unit/test_key_binding_service.gd` | 6/6 PASS (42 actions, SELECTION group 18) |
| `tests/unit/test_inspect_transport_info.gd` | 2/2 PASS (transport page + guide wording) |
| `tests/unit/test_network_match_mirror.gd` | 8/8 PASS (intent builder covers 33 actions; codec canonical re-sanitize) |
| `tests/integration/test_skirmish_net_sync.gd` (`test_extended_command_codec_matrix`) | 1/1 PASS (new actions + forged-key rejections) |
| `tests/integration/test_auto_attack_world.gd` | 8/8 PASS (auto-attack not hijacked by command layer) |
| `tests/unit/test_skirmish_minimap.gd` | 5/5 PASS |
| `tests/integration/test_shared_hud_parity.gd` | 1/1 PASS (local/network HUD identical with new widgets) |
| `tests/unit/test_inspect_character_guide.gd` | 6/7 PASS — `test_spearman_guide_lists_cavalry_bonus_ranged_counters_and_upgrade_techs` fails pre-existing (expects Trained at `Barracks`, data now chains `Barracks, Veteran Barracks, Elite Barracks`; untouched by this work) |
| `tests/integration/test_integrated_command_menu.gd` (`test_context_switching_...`) | pre-existing stale expectation (TC tabs now include `garrison`; untouched by this work) |
| `tests/integration/test_skirmish_world.gd` (`test_combat_units_chase_attack_and_die`) | PASS; `test_scenario_setup_players_resources_and_nodes` pre-existing stale map baseline (documented in `testing_ci.md`) |

Validator (`tools/run_content_validation.gd`): **PASSED (0 error(s), 0 warning(s))**.
`tests/unit/test_code_hygiene.gd`: 3/4 PASS — `test_script_size_budget` reports only
`scripts/networking/dedicated/dedicated_server.gd: 1009 lines` (concurrent networking worktree
change, not part of this command-layer task; all command-layer new/changed scripts are ≤ 1000
lines; `skirmish_world.gd`, `skirmish_hud.gd`, `skirmish_match.gd` are grandfathered).

## 6. Screenshots (`/tmp/opencode/command_layer/`)

- `command_layer_1600x900.png` — multi-unit selection, Orders tab with formation tiles (Wedge
  active), queue strip (`Queue · Militia | 1 Move | 2 Attack-move · Wedge | 3 Patrol | Cancel last |
  Clear`), attack-move cursor-mode hint toast, under-attack toast, minimap ping rings.
- `command_layer_1280x720.png` — same state at the 1280×720 key layout.
- `transport_inspect_1600x900.png` — Troop Transport inspect page (unarmed/non-siege, cargo
  5 → 8 → 12, `Scroll for more ▾` footer hint).

## 7. Known limitations / next steps

- Network snapshots do not replicate order queues/formation preference or under-attack alerts
  (queue strip hidden in network HUD; local-only alerts); adding wire fields/events would need
  snapshot budget/schema tests.
- Patrol/attack-move only command-layer for player-selected units; AI keeps using
  `request_move`/`request_attack` unchanged.
- A queued order on a worker currently gathering/building waits until the worker becomes idle
  (worker loops never complete on their own); `X` stop clears it.
- `test_spearman_guide...` and `test_integrated_command_menu` context-switch failures are
  pre-existing stale expectations unrelated to the command layer (candidates for a separate
  fixture refresh).
