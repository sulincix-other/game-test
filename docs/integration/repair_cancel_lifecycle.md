# Repair / cancellation / refund lifecycle (server-authoritative)

Status: implemented vertical slice for scorecard category #5 (local + network command layer).
All outcomes (ownership, state, costs, refunds, healing) are decided by `SkirmishWorld`;
clients only send intents and render authoritative feedback.

## 1. Rules and formulas

### 1.1 Cancel construction site — `request_cancel_construction(player_id, building_entity_id)`

- Eligible: match live, active player, own alive building, **not constructed**, not
  canceled, not upgrading (sites can never be upgrading). Enemy/missing entities
  reject `not_owner`; completed buildings reject `already_constructed`.
- Refund: exact placement cost snapshot stored at placement time
  (`_building_placement_costs[entity_id]`, captured from the definition cost spent by
  `request_build` / `request_build_wall_line`). Falls back to the current definition
  cost only for sites spawned without going through placement. Refunded **once**
  through `ResourceInventory.refund_cost`.
- Cleanup (`_despawn_canceled_building`): marks `BuildingEntity.mark_canceled()`
  (`is_alive()` becomes false, selection ring hidden, upgrade state cleared), stops
  builders (`TASK_IDLE`), prunes the building id from every `_wall_chain_queues`
  entry (empty queues erased), stops attackers/repair crews, clears production queue,
  rally point, tower cooldown, field depletion flag, gate/wall-breach caches,
  invalidates routes, erases placement cost, removes it from `_entities`, emits
  `entity_removed` and `building_construction_canceled(entity_id, refund)`, and
  `queue_free()`s the node. No death morale, elimination refresh or victory check
  runs for a voluntary cancel.
- Feedback: `Construction canceled: refunded <cost>.` (non-error). Repeated or late
  cancels reject (`not_owner` / `already_constructed`) with no second refund.
- HUD read-only helpers: `get_construction_refund(entity_id)`,
  `can_cancel_construction(player_id, entity_id)`.

### 1.2 Cancel production queue entry — `request_cancel_production(player_id, building_entity_id, index = -1)`

- Eligible: match live, active player, own alive **constructed** building, non-empty
  queue, valid index (`-1` resolves to the last entry; out of range rejects
  `invalid_index`, empty queue rejects `empty_queue`). Enemy rejects `not_owner`.
- Paid cost snapshot: `SkirmishProductionService.enqueue(..., paid_cost)` stores the
  exact resources spent (`get_unit_cost` for training, `get_drill_cost` for drill
  conversions) privately on the entry. Public `get_entries` /
  `get_production_queue_entries` keep their exact two-key shape
  `{"unit_id", "is_drill"}`; stored cost is read through `get_entry_cost(entity_id, index)`.
  Legacy entries without a snapshot fall back to current rules.
- Cancel semantics (`SkirmishProductionService.cancel_entry`): removes the entry and
  returns `{ok, reason, unit_id, is_drill, cost, index, was_front, queue_length}`.
  Canceling the front entry resets progress to `0.0` so the next entry starts cleanly
  and the canceled unit never spawns; canceling a later entry leaves active progress
  untouched. Refund is credited once; repeated cancel rejects.
- Population: `get_population` counts **live** units only; queued units never reserve
  population, so canceling changes no cap/used bookkeeping. A drill cancel refunds the
  discounted drill cost only (the consumed Worker is not restored).
- Feedback: `Production canceled: <unit> — refunded <cost>.`
- HUD helpers: `get_production_cancel_preview(entity_id, index = -1)`,
  `can_cancel_production(player_id, entity_id, index = -1)`.

### 1.3 Cancel active upgrade — `request_cancel_upgrade(player_id, building_entity_id)`

- Eligible: match live, active player, own alive constructed building currently
  `is_upgrading()`. Idle/completed buildings reject `not_upgrading`, enemy
  `not_owner`, unfinished `not_constructed`.
- Refund: paid target-definition cost snapshot stored at upgrade start
  (`_upgrade_paid_costs[entity_id]`); refunded once. Completion erases the snapshot
  before/at swap, so completed upgrades reject `not_upgrading` with no refund.
- State: `BuildingEntity.cancel_upgrade()` clears `_upgrading`, progress and target;
  the previous definition, stats, health and visuals were never swapped, so the
  building remains the old tier and can restart the upgrade (charged again from 0%).
- Feedback: `Upgrade canceled: <target> — refunded <cost>.`; signal
  `upgrade_canceled(entity_id, target_id, refund)`. Death mid-upgrade still gives no
  refund (existing behavior, snapshot erased on death).
- HUD helpers: `get_upgrade_cancel_preview(player_id, entity_id)`,
  `can_cancel_upgrade(player_id, entity_id)`.

### 1.4 Cancel active research — `request_cancel_research(player_id, tech_id)`

- Eligible: match live, active player, known tech, and `tech_id` is exactly the
  player's currently active research (`TechnologyService.cancel_research`). Idle or
  other-tech requests reject `not_in_progress`, completed `already_researched`,
  unknown `unknown_tech`; enemy/unknown player rejects `not_owner`/`not_in_progress`.
- Effects: active tech cleared, elapsed reset to 0, tech stays unresearched and
  immediately restartable; no `research_completed`, no effects applied.
- Refund: paid cost snapshot `_research_paid_costs[player_id]` (stored after a
  successful start, erased on completion or cancel) refunded once. Repeated
  start/cancel cycles return the exact cost every time (net zero, no gain exploit).
- Feedback: `Research canceled: <tech> — refunded <cost>.`; signal
  `research_canceled(player_id, tech_id, refund)`.
- HUD helpers: `get_research_cancel_preview(player_id, tech_id)`,
  `can_cancel_research(player_id, tech_id)`.

### 1.5 Building repair — `request_repair(player_id, worker_ids, building_entity_id)`

Pure rules live in `scripts/domain/economy/repair_rules.gd` (`RepairRules`):

- Eligibility: match live, active player, own alive **constructed** building with
  `health < max_health` (`RepairRules.is_damaged`), not upgrading, not already being
  repaired (`repair_in_progress`). Full health rejects `full_health`, unfinished
  `not_constructed`, enemy `not_owner`, upgrading `already_upgrading`. Construction
  sites and upgrading buildings cannot be repaired; `can_upgrade_building_to` rejects
  `repair_in_progress` while a crew is active (and `_upgrade_error_message` explains it).
- Workers: at least one own alive land Worker (`_collect_owned_workers`); empty/wrong
  owner/non-worker rejects `no_worker`; ships reject `no_worker` with
  `Ships cannot repair buildings.` Workers switch to `SkirmishUnitEntity.TASK_REPAIR`
  (HUD status `Repairing`, build animation already maps `repair` to BUILD).
- Cost (charged once up front for the missing health at order time):
  `cost[kind] = ceil(original_definition_cost[kind] * (missing_hp / max_hp) * 0.5)`.
  Any positive damage on a priced kind costs at least 1; full `0 -> max` repair costs
  exactly 50% of the original building cost, capped at 50% of rebuild and strictly
  below the missing-HP share (never cheaper than proportional rebuild, no free
  top-offs). Cost sanity: `can_repair` rejects `not_enough_resources` before mutation.
- Speed (server-authoritative, per tick): each arrived worker contributes
  `get_effective_build_power()`; healing per tick is
  `max_health / build_time_seconds * 0.5 * total_build_power * delta`
  (`RepairRules.heal_for_delta`). A full repair therefore takes twice as long as
  building the same structure per worker — repair is resource-efficient but slower
  than rebuilding and cannot be used as a faster reset. Nation build-speed effects
  flow through `get_effective_build_power()`.
- Safety: healing is capped by both the prepaid `remaining_hp` and
  `max_health - current_health` (`UnitState.heal` also clamps to max), so HP can
  never exceed max and new damage during a repair is not healed for free (prepaid
  work is exhausted, crew stops, `Repairs on <name> halted.`). When the prepaid work
  completes at full health the crew goes idle, state clears and
  `repair_completed(entity_id)` + `<name> repaired.` fire.
- Interruption: workers are ordinary worker tasks — move/stop/gather/build/attack
  replaces `TASK_REPAIR`; crew pruning removes workers no longer on `TASK_REPAIR`
  targeting the building, and when none remain the state clears (`repair_stopped`).
  Worker death/consumption detaches from repair states (`_detach_worker_from_repairs`,
  signal `repair_stopped(id, &"worker_died" | &"worker_consumed")` + contextual error
  toast). Building death/cancel stops the crew (`repair_stopped(id, &"building_removed")`).
  Re-issuing repair after interruption charges the then-missing HP again.
- HUD helpers: `get_repair_info(entity_id, player_id = 0)` (health, cost, estimated
  seconds, eligibility, active repair remaining), `can_repair_building(player_id, id)`,
  `is_building_being_repaired(id)`, `get_repair_remaining_hp(id)`.
- Signals: `repair_started(entity_id, worker_ids)`, `repair_completed(entity_id)`,
  `repair_stopped(entity_id, reason)`.

### 1.6 Manual gate control — intentionally skipped

The gate system is an automatic proximity state machine (`closed/opening/open/closing`
driven by `_tick_gates`, friendly-in-radius triggers, overlap reversal). There is no
explicit hold-open/hold-closed gate control state and adding one would conflict with
the existing auto-trigger contract and gate tests. Therefore **no `request_toggle_gate`
or HUD tile is faked**; this remains a follow-up if a manual override state is designed.

## 2. HUD / UX

Shared `SkirmishHud` (local + network scene) intents: `cancel_construction_requested`,
`cancel_production_requested(entity_id, index)`, `cancel_research_requested(tech_id)`,
`cancel_upgrade_requested(entity_id)`, `repair_requested(entity_id)`.

| Context | Tile | Notes |
|---|---|---|
| Own construction site (`building_progress` list) | `cancel_construction` row | `Cancel construction (refund <cost>)`, tooltip explains refund; only rendered when the world exposes the lifecycle getters (stub worlds unchanged). |
| Own building Train tab (queue non-empty) | `cancel_production` tile (`Cancel Active` if single, else `Cancel Last`) | Tooltip `Cancel <unit> — refund <cost>.`, state text `Refund <cost>`; sends index `-1` so a stale snapshot cannot target the wrong slot. |
| Own building Research tab (active research) | `cancel_research` tile | Tooltip `Cancel research on <tech> — refund <cost>.` |
| Own building Upgrade tab (upgrading) | `cancel_upgrade` tile | Tooltip `Cancel upgrade to <target> — refund <cost>.` |
| Worker selection → Worker tab | `repair:<building_entity_id>` tile per own damaged constructed building | Name `Repair <Building>`, cost strip = repair cost, tooltip `Restores up to N HP...`, state `Repair N HP — <cost>`; while active shows `Repairing — N HP left` dimmed. |
| Building selection status | status line | `Damaged — select Workers to repair` / `Repairing — N HP left` appended for own damaged buildings. |

All world rejections emit contextual error toast via `feedback` (`_lifecycle_error_message`);
successes emit refund/repair messages listed above and refresh the menu/selection
(`entity_removed` prunes canceled sites from selection). Combat log records world
feedback through the existing match wiring.

## 3. Network coverage

5 new actions added to the strict allowlist (`SkirmishCommandCodec`): **33 → 38**
actions — `cancel_construction` (`building_entity_id`), `cancel_production`
(`building_entity_id`, optional `index` int `-1..31` default `-1`), `cancel_research`
(`tech_id`), `cancel_upgrade` (`building_entity_id`), `repair` (`worker_ids` bounded
1..64 + `building_entity_id`). Unknown/forged keys, non-int/bad indexes, invalid ids
and empty worker arrays reject with `{}`; monotonic request IDs and existing rate
limits are unchanged.

- `SkirmishCommandExecutor` maps the 5 actions to the world `request_*` methods
  (ownership/cost validation stays in the world).
- `NetworkMatchIntents.build_*`, `SkirmishRoomClient.request_*`, `NetworkMatchInput.issue_*`,
  `NetworkMatchHudGlue.on_*`, and `NetworkSkirmishMatch` signal wiring added.
- `NetworkHudWorld` exposes read-only previews (`get_construction_refund`,
  `can_cancel_construction`, `get_production_cancel_preview`, `can_cancel_production`,
  `get_research_cancel_preview`, `can_cancel_research`, `get_upgrade_cancel_preview`,
  `can_cancel_upgrade`, `get_repair_info`, `can_repair_building`) so the shared HUD
  enables the same tiles from mirror state.
- Network tests: codec/intent allowlist unit tests updated 33→38; executor routes all
  5 actions with owner checks; network HUD test presses construction/production/
  research cancel and repair tiles and verifies validated bridge requests (no
  client-authored outcomes/refunds).

### Network residual limitations (documented, not hidden)

- **Upgrade cancel tile is local-only:** snapshots do not replicate `upgrading` state
  or upgrade target (`NetworkHudEntity.is_upgrading()` is always false), so network
  HUD never shows `cancel_upgrade`; the server action/executor still work if sent.
  `get_upgrade_cancel_preview` returns `not_upgrading` until snapshot coverage exists.
- **Production queue preview is approximate on network:** snapshot carries only
  `queue_count`, front unit id and progress; cancel preview shows front-unit cost/label
  and the HUD always requests index `-1`; the server refunds the exact stored paid cost
  of the removed entry.
- **Repair crew/status is not replicated:** network HUD shows damaged status and can
  issue repair; in-progress remaining HP/repairing tile state is local-only.
- **Placement refund preview uses definition cost** on network (local world uses the
  exact stored placement snapshot); server refund is authoritative.
- **Manual gate toggle** not implemented (see 1.6).
- Core docs (`NETWORKING.md`, `TECHNICAL_DESIGN.md`, `GAME_DESIGN.md`, `TESTING.md`)
  still say 33 actions; lead/docs-sync should update the allowlist count to 38.

## 4. Tests

- `tests/unit/test_repair_cancel_rules.gd` (4 tests): RepairRules formula/rounding/cap/
  speed; ProductionService stored cost/cancel/progression/front-reset/drill snapshot;
  TechnologyService cancel/restart/no-effects/completed rejection; codec + intents
  strict validation for all 5 actions (38-action allowlist).
- `tests/integration/test_repair_cancel_world.gd` (8 tests): construction cancel full
  refund once/double/enemy/completed/workers freed/footprint reusable; wall-chain
  prune + idle worker; production cancel stored/discounted cost, back/front/invalid/
  enemy/empty, no spawn, next-entry progression, population consistency; upgrade
  cancel refund once/state retained/enemy/completed/restart; research cancel refund/
  no effects/enemy/unknown/wrong/completed/restart-cancel net-zero/restart completion;
  repair heal-to-full/charge-once/cap/free workers/full-health/enemy/no-worker/
  non-worker/unaffordable; interruption/worker-death/upgrade-lock/overheal cap;
  executor routing + ownership for all 5 actions + room client wrappers.
- `tests/integration/test_repair_cancel_hud.gd` (3 tests): local construction cancel
  row click/refund/feedback; damaged status + Worker-tab repair tile click/cost/
  repairing tile/status/completion; production/research/upgrade cancel tiles,
  tooltips, refunds, feedback, tile disappearance; network HUD tiles send validated
  `cancel_construction`/`repair`/`cancel_production`/`cancel_research` intents.
- Updated allowlist count tests: `tests/unit/test_command_layer_codec.gd`,
  `tests/unit/test_network_match_mirror.gd`, `tests/integration/test_garrison_alarm_network.gd`.

## 5. Files touched

- `scripts/domain/economy/repair_rules.gd` (new pure rules)
- `scripts/entities/skirmish/building_entity.gd` (`mark_canceled`/`is_canceled`, canceled sites report not alive)
- `scripts/entities/skirmish/skirmish_unit_entity.gd` (`TASK_REPAIR`, `order_repair`)
- `scripts/application/services/skirmish_production_service.gd` (paid cost snapshot, `get_entry_cost`, `cancel_entry`, `resolve_index`)
- `scripts/application/services/technology_service.gd` (`can_cancel_research`, `cancel_research`, `research_canceled`)
- `scripts/application/services/skirmish_worker_service.gd` (`assign_repair`, `_tick_repair`)
- `scripts/application/services/skirmish_world.gd` (lifecycle signals, paid-cost snapshots, cancel/repair APIs, helpers, tick/cleanup hooks)
- `scripts/presentation/skirmish/skirmish_hud.gd` (signals, tiles, feedback helpers, click dispatch)
- `scripts/presentation/skirmish/skirmish_match.gd` (handlers, damaged/repairing status)
- `scripts/presentation/skirmish/skirmish_hud_format.gd` (`repair` worker status label)
- `scripts/networking/skirmish/skirmish_command_codec.gd`, `skirmish_command_executor.gd`, `skirmish_room_client.gd`
- `scripts/presentation/match/network_match_intents.gd`, `network_match_input.gd`, `network_match_hud_glue.gd`, `network_skirmish_match.gd`, `network_hud_world.gd`
- `tests/unit/test_repair_cancel_rules.gd` (new), `tests/integration/test_repair_cancel_world.gd` (new), `tests/integration/test_repair_cancel_hud.gd` (new)
- `tests/unit/test_command_layer_codec.gd`, `tests/unit/test_network_match_mirror.gd`, `tests/integration/test_garrison_alarm_network.gd` (allowlist 33→38 + builders)
