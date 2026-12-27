# Priest & Unit Conversion

User request (TR): "Bir rahip ile birim ele geçirme ekle." — A new shared support
unit, the **Priest** (`unit.priest`), channels an enemy land unit for a few
seconds, converts it to the Priest owner's side for a limited time, then the
unit reverts to its original owner if it is still alive. All gameplay rules are
server-authoritative and deterministic.

## 1. The Priest unit (`data/units/priest.tres`)

| Stat | Value |
|---|---|
| Id / name / model | `unit.priest` / Priest / `unit.priest` (falls back to capsule until a model exists) |
| Role / domain | `support` / `land` |
| Health / speed | 90 HP / 4.8 m/s |
| Attack | 8 damage, 5.0 m range, 1.6 s interval, `magic` damage, `light` armor |
| Economy | gather 0, carry 0, build 0 (cannot work) |
| Cost / time / pop | 80 wood, 70 gold, 22 s, 2 population |
| Formation | `loose` |
| Conversion | `can_convert = true`, range 7.0 m, channel 2.5 s, cooldown 16 s, converted duration 30 s, interrupt cooldown 3 s |

Content wiring: `SkirmishContentRegistry.UNIT_FILES` (68 registered units at
landing: 60 shared + 8 nation-unique; Priest was the 55th shared unit before
five naval units landed concurrently), `data/ages/castle.tres` `unlocked_units`,
and `data/buildings/monastery.tres`
`trains = [unit.monk, unit.war_priest, unit.priest]`.
The Priest is **shared** content: every nation can train it and it never
appears in a `NationDefinition.unique_units` list.

Conversion profile fields on `UnitDefinition` (defaults keep existing units
unchanged): `can_convert = false`, `conversion_range = 7.0`,
`conversion_channel_seconds = 2.5`, `conversion_cooldown_seconds = 16.0`,
`conversion_duration_seconds = 30.0`, `conversion_interrupt_cooldown_seconds = 3.0`.
`validate()` rejects negative values for every field; when `can_convert` is
true it additionally requires `conversion_range >= 1.0`,
`conversion_channel_seconds > 0` and `conversion_duration_seconds > 0`.

## 2. Rules (`scripts/domain/combat/conversion_rules.gd`)

Pure static helpers shared by the service, AI and tests:

- `is_convertible_unit(definition)`: land, non-worker, not a converter
  (`not can_convert`, so Priests are immune), `max_health > 0`. Ships, workers
  and Priests can never be converted.
- `is_within_range(a, b, range_m, tolerance = 0.0)`: flat XZ distance
  `<= range_m + tolerance` (Y ignored); negative range or non-finite input is
  false.
- `is_channel_complete(elapsed, channel_seconds)` (epsilon 0.0001, channel must
  be > 0), `clamp_cooldown(value)` (>= 0, non-finite -> 0),
  `should_revert(remaining, delta)` (`remaining - delta <= 0`),
  `roll_cooldown(cooldown, remaining, delta)` (clamped to `[0, cooldown]`).
- `REASON_*` StringName constants: `invalid_priest`, `not_owner`,
  `priest_dead`, `not_a_priest`, `priest_channeling`, `cooldown`,
  `invalid_target`, `target_not_enemy`, `target_dead`,
  `target_not_convertible`, `target_reserved`, `target_converted`,
  `out_of_range`, `order_changed`, `target_out_of_range`, `target_died`,
  `priest_died`, `target_owner_changed`.

### Request validation order (`ConversionService.request_convert`)

1. priest exists & alive -> `invalid_priest` / `priest_dead`
2. owned by requesting player -> `not_owner`
3. `definition.can_convert` -> `not_a_priest`
4. not already channeling -> `priest_channeling`
5. cooldown is 0 -> `cooldown`
6. target exists & alive -> `invalid_target` / `target_dead`
7. target owned by another valid player -> `target_not_enemy`
8. target convertible -> `target_not_convertible`
9. target not under an active conversion -> `target_converted`
10. target not reserved by another channel -> `target_reserved`
11. flat distance `<= conversion_range` (strict, no grace) -> `out_of_range`

Accepted requests stop the Priest's current orders and begin a 2.5 s channel.
While channeling, the Priest is skipped by unit task ticks (no movement, no
attack ticks, no auto-acquire) and still counts for population.

### Channel, completion, revert

- Each `advance(delta)` decrements cooldowns, ticks active conversions
  (`remaining - delta`; `<= 0` removes the record and emits
  `conversion_reverted`), then ticks channels in insertion order.
- A channel breaks (interrupt cooldown = `min(3.0, 16.0) = 3.0 s`) when the
  Priest is dead/gone (`priest_died`, no cooldown kept on a dead Priest), the
  target is dead/gone (`target_died`), the target owner changed
  (`target_owner_changed`), or the target leaves `range + 0.5 m` grace
  (`target_out_of_range`).
- On completion the Priest gets the full 16 s cooldown and the target is
  registered as converted for 30 s (`original_player_id`, `converted_player_id`,
  `remaining_seconds`, `total_seconds`). The world immediately switches
  ownership, clears the unit's orders/cargo, re-tints its team visuals and
  refreshes both players' populations.
- Converted units revert after 30 s to the original owner (even if the Priest
  has died since). A converted unit that dies simply drops its record and never
  reverts. After a revert (or after the conversion ends) the unit can be
  converted again.

## 3. Service API (`scripts/application/services/conversion_service.gd`)

Signals: `conversion_started(priest_entity_id, target_entity_id, owner_player_id)`,
`conversion_completed(target_entity_id, from_player_id, to_player_id, duration_seconds)`,
`conversion_cancelled(priest_entity_id, target_entity_id, owner_player_id, reason)`,
`conversion_failed(player_id, priest_entity_id, target_entity_id, reason)`,
`conversion_reverted(target_entity_id, to_player_id)`.

Methods: `configure(world)`, `reset()`,
`request_convert(player_id, priest_entity_id, target_entity_id) -> {ok, reason}`,
`advance(delta)`, `cancel_for_priest(priest_entity_id, reason = &"order_changed") -> bool`,
`notify_unit_removed(entity_id)`, `get_cooldown_remaining`, `is_channeling`,
`get_channel_target`, `get_channel_progress`, `get_active_conversion`,
`is_converted`, `get_conversion_remaining`, `get_converted_unit_ids(player_id)`
(sorted ascending), `get_state_snapshot()` (plain serializable channels /
cooldowns / conversions with explicit deterministic order arrays).

## 4. World API & events (`SkirmishWorld`)

- `get_conversion_service()`, `request_convert_unit(player_id, priest_entity_id, target_entity_id) -> bool`,
  `is_priest_channeling(entity_id)`, `get_priest_conversion_progress(entity_id)`,
  `get_priest_cooldown_remaining(entity_id)`, `get_unit_conversion_status(entity_id)`
  (empty or `{remaining_seconds, total_seconds, converted_player_id, original_player_id}`),
  `get_converted_unit_ids(player_id)`, `stop_unit_orders_for_conversion(entity_id)`.
- World signals: `unit_conversion_started(priest, target)`,
  `unit_converted(unit, from_player_id, to_player_id, duration_seconds)`,
  `unit_conversion_reverted(unit, to_player_id)`,
  `unit_conversion_cancelled(priest_entity_id, target_entity_id, reason)`.
- EventBus topics: `unit_conversion_started`, `unit_converted`,
  `unit_conversion_reverted`, `unit_conversion_cancelled`.
- Every explicit world order for a channeling Priest (`request_move`,
  `request_stop`, `request_attack`, gather/build assignments) cancels the
  channel with `order_changed` and the 3 s interrupt cooldown.
- Feedback (world `feedback` signal): start "Priest is converting `<Target>`.";
  completion converter "`<Target>` converted to your side for 30s!" and victim
  "Your `<Target>` was converted by an enemy Priest!" (error); revert original
  "`<Target>` returned to your command." and converter "`<Target>` broke free
  and returned to the enemy." (error); cancels "Conversion cancelled: target
  left range." / "…target died." / "…priest died." / "…target changed sides.";
  failures "Priest cannot convert that unit.", "Target out of range.",
  "Priest ability is on cooldown.", "That unit is already being converted.",
  "Select an enemy unit to convert.", etc.
- `SkirmishUnitEntity.set_owner_player_id(new_owner)` updates
  `owner_player_id` and the `UnitState` owner, clears carried cargo and orders
  via `order_stop()` and re-applies `TeamColorApplier` for the new team color.
- Old owner orders are rejected by the existing ownership checks; the new owner
  can move/attack the unit; the converted unit counts toward the converter's
  population.

## 5. Player controls, HUD, presentation

Right-click an enemy land unit with a ready own Priest selected to convert.
HUD selection panel shows conversion status ("Convert — Ready" / cooldown /
"Converting `<Target>` 45%"; converted units show "Converted — returns in
`<N>`s"). Match scene handlers and HUD snippets live in
`docs/integration/priest_conversion.md` (HUD pass 3b and the models agent owned
those files while this feature landed). The world already re-tints visuals on
ownership change, so the match scene only needs to refresh selection/panels on
`unit_converted` / `unit_conversion_reverted`.

## 6. AI (`scripts/ai/skirmish_ai_controller.gd`)

- Trains `unit.priest` from a constructed Monastery once Castle age is reached,
  when affordable and the AI has fewer than 2 living or queued Priests; Priests
  are excluded from the generic Monastery train rotation so the cap holds.
- Every ~1 s simulated, each living, ready, non-channeling AI Priest converts
  the nearest eligible enemy unit within 7 m (ties: lowest entity id; targets
  sorted by entity id). AI ignores units already converted.
- Channeling Priests are excluded from AI attack orders so the AI never breaks
  its own channel; attack waves otherwise treat converted units as AI-owned via
  normal owner checks.

## 7. Balance notes

- 150 total resources and 2 population for a 90 HP / 4.8 speed support caster
  with an 8 damage / 5 m magic attack. A 30 s conversion swings a fight by one
  enemy unit (up to ~3 pop of value, e.g. a Knight) but requires 2.5 s of
  uninterrupted channel inside 7 m and has a 16 s cooldown (3 s if interrupted).
- Workers, ships and Priests are immune, so conversion never steals economy or
  creates Priest chains. A converted unit keeps its current HP; players can
  focus it down to deny the revert.
- AI fields at most 2 Priests so the mechanic stays a support tool rather than
  a mass-conversion snowball.

## 8. Tests

- `tests/unit/test_conversion_rules.gd`: eligibility, range/grace, timing and
  cooldown helpers, reason constants, `UnitDefinition` conversion validation,
  exact `priest.tres` profile.
- `tests/integration/test_priest_conversion_world.gd`: registry/age/Monastery
  wiring and shared status, validation matrix with reasons and feedback,
  start/channel/complete with ownership switch, cleared orders, old-owner
  rejection / new-owner control, population refresh, signals/EventBus/feedback,
  revert after 30 s, no revert on death, revert after Priest death,
  re-conversion, reservation, interrupt vs full cooldown, range-loss, order,
  target-death, Priest-death and owner-change cancels, deterministic insertion
  order, defensive dead-state branches, snapshot serialization, reset/invalid
  ids, and AI training cap + AI conversion.
- Count assertions updated for the Priest plus concurrent roster merges:
  `tests/unit/test_ages.gd` (68 registered units = 60 shared + 8 nation-unique,
  33 buildings, age units 9/26/52/60; nation-unique items excluded from age
  unlock lists), `tests/unit/test_skirmish_definitions.gd` (68 units, 33
  buildings, 25 buildable ids), `tests/unit/test_skirmish_ages.gd` (26 Feudal,
  52 Castle, 60 Imperial unlocked units),
  `tests/unit/test_roster_expansion.gd` (68 units, 33 buildings, 25 buildable,
  cumulative `[9,9,5] / [26,17,12] / [52,26,17] / [60,29,20]`), and
  `tests/integration/test_skirmish_world.gd` (7 worker specializations).
  `tests/unit/test_roster_wave2.gd` needed no change (floor/membership checks).

## 9. Known limitations

- No dedicated channel bar/ring VFX yet; `get_priest_conversion_progress` and
  the EventBus topics are ready for a presentation listener.
- `unit.priest` has no dedicated low-poly model yet (primitive capsule fallback);
  the spec is recorded in `docs/integration/priest_conversion.md`.
- Right-click conversion routing in `skirmish_match.gd` and the HUD status line
  in `skirmish_hud.gd` are delivered as integration snippets because those
  files were owned by the HUD pass 3b agent at landing time.
- "Dead unit" validation branches (`priest_dead` / `target_dead`) are
  defensive: normal deaths remove the unit from the world registry immediately,
  so requests against a removed id report `invalid_priest` / `invalid_target`.
- Only two players exist in Skirmish; "target converted" is observable when the
  victim's Priest tries to convert back a unit currently converted away.
- At landing, a few unrelated suites (`test_skirmish_match`,
  `test_content_models`) have failures caused by concurrent agents' in-flight
  content/UI changes (map title seeds, 7 worker specializations, HUD BuildBar
  layout, model mesh budgets), not by the Priest feature; details and per-suite
  counts are in `docs/integration/priest_conversion.md`.
