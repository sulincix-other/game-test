# Trader Delivery (Market / Bazaar only + half-to-gold conversion)

User request (TR): "trader olan worker yalnızca market / bazar binasına kaynak
bırakabilsin. bıraktığı kaynağın yarısı altına dönüşsün."

Server-authoritative rules live in `SkirmishWorld` and
`SkirmishWorkerService`; clients only send the existing deliver/gather intents.

## Rules

- A Worker specialized as **Trader** (`worker.trader`, detected through
  `SkirmishUnitEntity.is_trader_worker()`) may deposit cargo **only** at an
  own, alive, completed **Market** (`building.market`) or **Bazaar**
  (`building.bazaar`).
- Every other building (Town Center, Resource Camp, Dock, Hunting Lodge,
  Shipyard, etc.) is rejected for Traders even if it normally accepts that
  resource kind.
- **Normal workers and all other specializations are unchanged**: they deposit
  full cargo at any building whose `dropoff_kinds` accepts the resource.
- **Bazaar** now shares the Market's full dropoff list
  (`dropoff_kinds = [wood, stone, gold, food]`) so it is both a Trader dropoff
  and a normal-worker dropoff. `market.tres`, `bazaar.tres` and
  `worker_specializations/trader.tres` role/description text were updated.
- Upgrading a Market into a Bazaar keeps the building valid for Traders;
  destroying/upgrading mid-delivery is revalidated every tick (cargo is kept
  and the Trader waits for a replacement).

## Conversion formula (`deposit_trader_cargo`)

For carried cargo of kind `K` and amount `N`:

| Cargo | Banked as original resource | Gold added |
|---|---|---|
| `wood`, `stone`, `food` | `resource_kept = N - floor(N * 0.5)` (ceil half; an odd unit stays the original resource) | `gold_added = max(0, roundi(floor(N * 0.5) * trade_bonus_multiplier))` |
| `gold` | `0` (`resource_amount` reports 0; `gold_amount = N`) | `N` banked 1:1, no conversion, no trade bonus |

- `trade_bonus_multiplier` comes from `SkirmishTechBonuses.get_trade_bonus_multiplier(spec)`
  using the Trader specialization's `trade_bonus_multiplier = 1.15`.
- Examples with the default 1.15 bonus: `10 wood -> 5 wood + 6 gold`,
  `9 wood -> 5 wood + 5 gold`, `1 wood -> 1 wood + 0 gold`,
  `7 stone -> 4 stone + 3 gold`, `20 food -> 10 food + 12 gold`,
  `10 gold -> 10 gold` (`resource_amount = 0`, `gold_amount = 10`).
- Nation gold-income multipliers and passive gold income are **not** applied
  to Trader conversion; the formula above is exact.
- `gold_changed` is emitted for the credited gold amount; the regular
  `inventory.add` path emits `resources_changed`/resource-specific signals;
  `trader_cargo_deposited` (see below) is emitted once per successful deposit
  and `feedback` reports the delivered resources/gold.

## Public API

- `World.TRADER_DROPOFF_BUILDING_IDS = [&"building.market", &"building.bazaar"]`
- `World.TRADER_REQUIRES_MARKET_MESSAGE = "Traders can only deliver to a Market or Bazaar."`
- `World.TRADER_MISSING_DROPOFF_MESSAGE = "Traders need a Market or Bazaar to deposit cargo."`
- `World.can_trader_deliver_to(building: BuildingEntity) -> bool` — alive,
  constructed Market/Bazaar.
- `World.get_trader_dropoff_ids(player_id: int) -> Array[int]` — sorted entity
  ids of that player's valid Trader dropoffs.
- `World.deposit_trader_cargo(worker: SkirmishUnitEntity, building: BuildingEntity) -> Dictionary`
  — validates trader/ownership/building/cargo, applies the conversion above,
  clears cargo on success, emits `gold_changed`, `trader_cargo_deposited` and
  feedback. Returns `{ok, reason, resource_kind, resource_amount, gold_amount}`;
  failure reasons: `not_trader`, `trader_requires_market`, `nothing_carried`,
  `incompatible_cargo`, `no_economy`.
- `World.notify_trader_missing_dropoff(player_id, worker_id)` — emits the
  missing-dropoff feedback at most once per player per
  `TRADER_DROPOFF_FEEDBACK_INTERVAL_SECONDS = 5.0` simulation seconds.
- Signal: `trader_cargo_deposited(player_id, worker_entity_id, building_entity_id, resource_kind, resource_amount, gold_amount)`.

## Manual and automatic delivery flow

- `World.request_deliver_resources(player_id, worker_ids, building_entity_id)`:
  carrying Traders targeting a non-Market/Bazaar return
  `{ok:false, reason:&"trader_requires_market", message:"Traders can only deliver to a Market or Bazaar."}`
  without touching cargo or wallets. Non-dropoff buildings still return
  `not_dropoff` for normal workers; mixed selections validate each carrying
  worker.
- Auto gather -> deliver (`SkirmishWorkerService`): `_find_nearest_dropoff` /
  `_is_valid_dropoff` filter by `_world.can_trader_deliver_to(building)` when
  the unit is a Trader. A Trader with cargo and no Market/Bazaar stays in
  `TASK_DELIVER` / `PHASE_TO_DROPOFF` with `dropoff_id = 0` (not `order_stop`),
  emits the throttled feedback message, and resumes automatically on the tick
  after a Market/Bazaar becomes completed.
- If a Trader loses its specialization, is reassigned, or a Market is
  destroyed/upgraded mid-delivery, the next delivery tick revalidates the
  target; failed `deposit_trader_cargo` keeps the cargo and falls back to
  waiting/retargeting.

## Tests

- `tests/integration/test_trader_delivery_world.gd` (7 tests): manual rejection
  matrix + Market acceptance, exact conversion matrix/signals/feedback, Bazaar
  Trader + normal worker deposits, auto-delivery conversion for wood/food/stone,
  no-Market waiting + throttle + auto-resume on completion,
  destroyed/upgraded Market and mid-delivery specialization switch, other
  specializations unaffected + deterministic repeats.
