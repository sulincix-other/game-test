# Nation-Specific Worker Training Cost (wood / food mixes)

User request (TR): "worker odun yerine uluslara göre farklı kaynakla üretilsin."
Follow-up correction (TR): "ulusa özel işçi maliyetinde taş ve altın kullanılmasın.
sadece odun veya et oranları değişecek. tam odun / tam et / odun az et fazla /
et fazla odun az"

Workers (`unit.worker`) cost a nation-specific **wood and/or food** mix (never
stone or gold). All gameplay authority stays on the server (`SkirmishWorld`);
the HUD reads `World.get_unit_cost(...)`.

## Data model (`NationDefinition`)

Exported fields in `scripts/domain/content/nation_definition.gd`:

- `@export_range(0, 10000, 1) var worker_cost_wood: int = 50` — wood charged
  per Worker; validated within `[0, 10000]` (error mentions `worker_cost_wood`).
- `@export_range(0, 10000, 1) var worker_cost_food: int = 0` — food charged
  per Worker; validated within `[0, 10000]` (error mentions `worker_cost_food`).
- No stone/gold worker-cost fields exist.
- Validation rejects negative/overflow values and a zero total
  (`worker_cost_wood + worker_cost_food must be greater than 0.`); both fields
  may be positive (mixed nations).
- `get_worker_cost() -> Dictionary` returns `{"wood": n}`, `{"food": m}`, or
  `{"wood": n, "food": m}` omitting zero entries (`{}` defensively when the
  total is 0).
- `get_worker_cost_label() -> String` returns e.g. `"15 wood, 35 food"`,
  `"50 food"`, `"50 wood"`, or `"Free"` for an empty defensive cost.

Authored nation data (`data/nations/*.tres`), every nation totals 50 units of
wood+food:

| Nation | `worker_cost_wood` | `worker_cost_food` | Mix | Label |
|---|---|---|---|---|
| `nation.aurelith` (Aurelith) | 15 | 35 | low wood + high food | `15 wood, 35 food` |
| `nation.dunescar` (Dunescar) | 0 | 50 | pure food | `50 food` |
| `nation.ironvale` (Ironvale) | 35 | 15 | high wood + low food | `35 wood, 15 food` |
| `nation.thornwood` (Thornwood) | 50 | 0 | pure wood | `50 wood` |

## World API and fallback

`World.get_unit_cost(player_id: int, unit_id: StringName) -> Dictionary`:

- Unknown unit -> `{}`.
- `unit.worker` **and** nations are active (`_nations_active == true`, set by
  nation-configured matches / `set_player_nation`) -> the player's nation's
  `get_worker_cost()` mix (fresh dictionary each call). Changing a player's
  nation mid-match updates the cost immediately.
- `unit.worker` in legacy/sandbox worlds where nations were never configured
  (`configure()` without nation data), or when a nation's defensive cost is
  empty -> falls back to the authored `UnitDefinition.get_cost()` (50 wood).
- Every other unit -> authored `UnitDefinition.get_cost()`.

`World.request_train` checks and spends the full cost dictionary atomically
via `ResourceInventory.can_afford_cost` / `spend_cost`: a mixed Worker needs
both wood and food at once (e.g. Aurelith 15 wood + 35 food; missing food
rejects without touching wood); a failed spawn refund uses the same effective
mix. Stone and gold are never charged for Workers. Spending food emits
`food_changed` through the inventory `changed` signal. Drill costs
(`get_drill_cost`), worker specialization fees, technology research, age
advancement and building upgrades keep their authored costs and are unaffected.

## AI

`SkirmishAiController` calls `_unit_cost(unit_id)`, which delegates to
`World.get_unit_cost` (dup copy) and falls back to the authored definition cost.
Worker/fighter/priest affordability checks use `_can_afford_cost` over the whole
mix (wood and food must both be covered for mixed nations).

`_desired_worker_distribution` -> `_prioritize_worker_cost_gatherer` ensures
every required Worker-cost pool that is low has a gatherer while the AI is still
growing toward its worker target and the stock is below `2 x cost`. It handles
both resource kinds of a mixed nation: it shifts slots from overstaffed donors
without taking the last gatherer of another low cost resource, adds a deficit
slot when the plan totals fewer than the worker count, and picks the larger
cost kind when only one worker exists. This keeps e.g. Aurelith
(15 wood + 35 food) and Ironvale (35 wood + 15 food) able to keep producing
Workers, alongside pure-food Dunescar and pure-wood Thornwood.

## HUD

`HUD._effective_unit_cost` calls `World.get_unit_cost(local_player_id, unit_id)`
and normalizes positive entries, so the Town Center Train tab shows the whole
mix: cost strip icons/amounts in wood, stone, gold, food order (`CostIcon_wood`
+ `CostIcon_food` and matching `CostAmount_*` labels), tooltip
`Cost: 15 wood, 35 food`, detail rows, `Need N wood, M food` state text when
either pool is short, affordability dimming against every required resource,
and the legacy label `Train Worker (15 wood, 35 food)`. Live resource signals
(`update_resources` and `update_food`) re-enable the tile once the full mix is
affordable. HUD tests:
`tests/unit/test_hud_worker_nation_cost.gd`,
`tests/integration/test_worker_nation_cost_hud.gd`.

## Tests and results

- `tests/integration/test_worker_nation_cost_world.gd` (7 tests, all pass —
  `/tmp/opencode/wnc_all_mix.log`): all four nations' exact wood/food mix,
  fresh copies, no stone/gold keys, labels, non-worker/unknown behavior;
  validation (negative, overflow, zero total, defensive getter); per-nation
  rejection matrix (wood short, food short, zero food with plenty wood),
  atomic mixed deduction, exact-cost wallet, decoy stone/gold untouched,
  worker spawn, `food_changed` emitted once for mixed spend; legacy 50-wood
  fallback and mid-match nation switches; drill/specialization unaffected;
  AI training with the nation mix and both-resource gather plans.
- `tests/integration/test_worker_nation_cost_hud.gd` (4 tests, all pass):
  real `SkirmishMatch` for Aurelith/Dunescar/Ironvale/Thornwood, Train tab
  tooltip, strip icons/amounts, tile data, legacy label, repeated Worker
  clicks draining wood/food, dim state and multi-resource `Need` text, income
  re-enable and post-income click.
- `tests/unit/test_hud_worker_nation_cost.gd` (6 tests, all pass): format
  helpers, exact four mixes, mixed affordability requiring both wood and food,
  live `update_food` refresh, non-worker costs unchanged, local player lookup,
  unusable payload fallback, String-key/zero normalization, world without
  `get_unit_cost`.
