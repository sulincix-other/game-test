# Enemy log and feedback visibility filtering

User request: "dusmanin yaptigi eylemlerin loglari bize gelmesin." Enemy/AI
actions and enemy-only combat events must not reach the local player's toasts,
combat log or EventBus-fed combat log entries.

## CombatLogProvider viewer filter (opt-in, default unchanged)

File: `scripts/presentation/ui_providers/combat_log_provider.gd`.

New API:
- `set_local_player_id(player_id: int)` / `get_local_player_id() -> int`:
  enables the built-in ownership filter for `player_id > 0`; `0` disables it.
- `set_entity_owner_resolver(resolver: Callable)` /
  `has_entity_owner_resolver() -> bool`: `Callable(entity_id: int) -> int`
  resolving an entity's owner at event time (`<= 0` / `-1` = unknown/freed).
- `set_event_visibility_filter(filter: Callable)`: extra predicate
  `(topic: StringName, payload: Dictionary) -> bool` applied after the built-in
  ownership check; returning `false` drops the event.
- `is_visibility_filter_enabled() -> bool`, `should_include_event(topic, payload) -> bool`.
- Manual `add_entry()` is never filtered. Filtered events are dropped on
  arrival before formatting and before the ring buffer, so `get_sequence_count()`
  only advances for visible entries.

### Rule matrix
1. Global ownerless topics (`GLOBAL_TOPICS`: `weather_changed`,
   `season_changed`, `map_event_started`, `map_event_ended`,
   `trade_route_updated`, `diplomacy_changed`) are always included and the
   resolver is never called for them. Ownerless `terrain_effect_applied` and
   `combat_log` payloads are also kept.
2. Any payload owner field (`OWNER_PLAYER_KEYS`: `player_id`,
   `owner_player_id`, `target_owner_player_id`, `attacker_player_id`,
   `caster_player_id`, `killer_player_id`, `to_player_id`, `from_player_id`,
   `converter_player_id`, `source_player_id`) equal to the local player id
   includes the event.
3. Otherwise referenced entity ids (`OWNER_ENTITY_KEYS`: `attacker_id`,
   `target_id`, `entity_id`, `unit_id`, `hero_id`, `caster_id`, `source_id`,
   `priest_id`, `killer_id`, `killer_entity_id`, `shooter_id`, `actor_id`,
   `converter_id`, `building_entity_id`) are resolved through the resolver; any
   local-owned entity includes the event. For `combat_hit` that means attacker
   OR target local; for `unit_died` the dead unit or its killer.
4. Enemy-only or neutral-only events (enemy vs enemy, enemy vs neutral
   animals, enemy training/completions/abilities/morale/XP, enemy losses) are
   excluded, as is unknown ownership on player-scoped topics.
5. With no local player and no custom filter every event is stored (legacy
   behaviour, existing tests unchanged).

## SkirmishMatch wiring

File: `scripts/presentation/skirmish/skirmish_match.gd` (log/feedback hunks only).
- `_setup_providers()` configures the provider before any world exists:
  `set_local_player_id(LOCAL_PLAYER_ID)` and
  `set_entity_owner_resolver(_resolve_entity_owner_player_id)`. The resolver
  resolves lazily at event time via `_world_call(&"get_entity_by_id", [id])`
  and `_entity_owner_player_id()` (duck-typed `owner_player_id`, null/freed ->
  `-1`).
- `_on_world_feedback` already drops `player_id != LOCAL_PLAYER_ID and
  player_id != 0`; ownerless (`0`) world notices still show and log.
- `_on_world_building_completed(building)` and `_on_world_unit_trained(unit)`
  now early-return (after `_refresh_hud(true)`) when the entity owner is not
  `LOCAL_PLAYER_ID`, so enemy/AI completions and training never toast or log.
  Null/freed payloads are silent and safe.
- Local build/input feedback (`_on_feedback`) is generated client-side for the
  local player's own placement/input errors and stays unchanged.

## Multiplayer feedback audit

- `scripts/networking/skirmish/skirmish_room_simulation.gd`: `_on_world_feedback`
  forwards through `_send_feedback(slot, message, is_error)` to the peer that
  owns that slot only (`_peer_for_slot`); `_feedback_raw` is used only for the
  invalid-command error broadcast to all peers.
- `scripts/presentation/match/dedicated_duel_client.gd::_on_feedback_received`
  only displays messages the server already addressed to this client.
- `skirmish_room_client.gd` re-emits `feedback_received` from the bridge
  unchanged. No extra presentation filter is needed for these paths; the
  EventBus combat-log filter still applies locally in every mode.

## Tests (exact results)

- `tests/unit/test_combat_log_provider.gd`: 10 tests, 0 failed. Added:
  default off + manual `add_entry` ignores filter; enemy-only combat/ability/
  death/training/completion/terrain dropped with no sequence advance;
  enemy-hits-us, us-hits-enemy, our loss, our training/completion, our XP/relic/
  terrain kept; unknown ownership dropped; global weather/season/map-event/
  trade/diplomacy/ownerless terrain/combat_log kept with zero resolver calls;
  clearing local player restores unfiltered behaviour; custom predicate and
  missing resolver cases.
- `tests/integration/test_enemy_log_filtering.gd` (real `SkirmishMatch` +
  `SkirmishWorld`): 3 tests, 0 failed. Enemy completion/training produce no
  toast/log; own completion/training still toast and log; enemy-only EventBus
  events never reach the HUD log; enemy hitting our unit (owner field and
  resolver-only payload) is logged; own unit loss logged, enemy loss hidden;
  unknown ids excluded; own `player_id` field logged without resolver; global
  weather/map event visible; `feedback` signal with enemy player id is dropped
  while ownerless and local feedback still show.
- `tests/integration/test_skirmish_hud_pass3b.gd`: combat log test updated to
  pass `target_owner_player_id: PLAYER` on synthetic `combat_hit` events so the
  local viewer filter keeps them; that test passes. (Other failures in the
  file are parallel content drift.)

## Known limitations

- Ownership is resolved at event time; an entity freed before a delayed event
  resolves to `-1` (unknown) and is treated as not-local.
- `chip`/chat/audio cue paths are outside this request; only toast, combat log
  and the combat log provider were filtered.
