# Harvest Logic Contract — Slaughter, Hunting, Chopping, Picking, Regrow, Log Piles

User request (TR): "koyunların kesildiğinde ölmesi ve o şekilde et üretilmesi. ağaçlardan da aynı şekilde odun üretilmesi ve benzeri mantıksal detayları belirle ve ekle."
→ Food/wood are produced only through the right physical stage: animals must die first (slaughtered by a worker or killed in combat) and become carcasses; standing trees must be chopped down and turn into a log pile; berries are picked and regrow; fish/minerals are worked with the existing gather loop. Builds on `docs/RESOURCE_VARIETY_CONTRACT.md`, `docs/TREE_CHOPPING_CONTRACT.md`, `docs/FOREST_AND_SCALE_CONTRACT.md`; layout counts (55 nodes) and yields are unchanged.

## 1. Authority, data and helper

- Server/domain authority stays in `SkirmishWorld` + `ResourceNodeEntity`; presentation only listens to signals/EventBus. No gameplay truth in FX/UI.
- New pure helper `scripts/entities/skirmish/harvest_state.gd` (`class_name HarvestState`, static only) holds the data-driven rule table (`RULES`), stage names, yield/deposit mapping, display names, kill feedback text and work multipliers. No balance numbers are duplicated in worker/world code.
- Runtime node state lives in `ResourceNodeEntity` (`_stage`, `_health`, `_max_health`, `_hit_progress`, `_regrow_timer`, `_kill_event_pending`, `_regrow_event_pending`). Definitions/rules are immutable.

## 2. Node kinds and stages

| Kind | Initial stage | Player/worker action | Result | Yield (unchanged) |
|---|---|---|---|---|
| `sheep` | `alive` (HP 30) | Worker gather order = slaughter (strikes 10 dmg / 0.8 s → 2.4 s); any combat damage also works | `carcass` at HP 0, same entity; stops wandering; display "Sheep Carcass" | meat 110 → `food` |
| `deer` | `alive` (HP 40) | Hunt: worker strikes (10 dmg / 0.75 s → 3.0 s) or combat; keeps fleeing (3.5 m trigger, 4.0 m/s, 9 m leash) while alive | `carcass`, display "Deer Carcass" | meat 150 → `food` |
| `boar` | `alive` (HP 80) | Hunt: worker strikes (10 dmg / 0.8 s → 6.4 s) or combat; boar keeps attacking nearby units 6 dmg / 1.4 s (prefers harvester) while alive | `carcass`, display "Boar Carcass" | meat 200 → `food` |
| `tree` (4 species) | `standing` | Worker gather order = chop strikes (pine 6, oak 8, birch 5, maple 7 hits, 0.75 s/hit); chips FX hook per hit | `felled` → world emits `tree_felled`, removes tree, spawns `logs` node at ground position | `logs` node = species wood yield (130–210) |
| `logs` ("Log Pile") | `intact` | Worker collects logs like old wood nodes; model key `resource.wood` | depleted → removed | wood (tree yield) |
| `wood` ("Wood Stack", starter) | `intact` | Worker collects bundles (existing loop) | depleted → removed | wood 110–140 |
| `berry` ("Berry Bush") | `intact` (ripe) | Worker picks berries (does not kill bush) | at 0 → `regrowing` for `regrow_seconds` 45 s, entity stays, not selectable/AI-invisible | then back to `intact` with full amount 320–380 → `food` |
| `fish` ("Fish Shoal") | `intact` | Only fishing boat nets it (existing loop, each tick = net haul) | depleted → removed | food 400 |
| `stone`/`gold`/`iron` | `intact` | Worker mining strikes (existing loop) | depleted → removed | stone/gold/iron (`iron` supported by rules, no layout nodes yet) |

Stage constants (`ResourceNodeEntity`, mirrored by `HarvestState`): `STAGE_INTACT`, `STAGE_ALIVE`, `STAGE_STANDING`, `STAGE_CARCASS`, `STAGE_REGROWING`, `STAGE_FELLED`. `is_animal_kind()` = sheep/deer/boar. `is_domestic()`/`is_wild()`/`is_naval_kind()` keep meaning; `is_fellable()` = `tree`.

## 3. Hard rules

1. **No meat without death**: `take()` returns 0 on `alive` animals, `standing`/`felled` trees and `regrowing` berry bushes. It only removes units from `intact` nodes and `carcass` nodes. Carcass meat equals the node's original max amount (no loss/gain on kill).
2. **No wood from a standing tree**: a tree's `get_remaining()`/`get_max_amount()` (its wood yield) never drops while standing. Chopping advances only `_hit_progress`/chop hits. Wood exists only in the spawned `logs` node after `tree_felled`. `handle_tree_felled` is guarded by the entity registry + stage, so parallel workers / repeated calls cannot spawn two piles or double the yield.
3. **`take()` legacy semantics stay** for stacks/stone/gold/fish and (new) carcasses/log piles; existing worker loops, specialization (`farmer`/`lumberjack` × on wood/tree/food kinds, `miner`, `fisherman`), tech/age gather multipliers and deposit mapping (`get_gathered_kind()` → side table: berry/sheep/deer/boar/fish → `food`, tree/logs/wood → `wood`) are unchanged.
4. **Work speed**: slave/hunt/chop work accumulates `delta × unit.get_harvest_work_multiplier(kind)` where the multiplier is `get_effective_gather_rate(kind) / definition.gather_rate` (1.0 generic, ×1.6 farmer on sheep/deer/boar/tree, ×1.8 lumberjack on tree, plus tech/age multipliers). Butcher/collect after the stage change uses the normal gather rate.
5. **Auto-continuation**: a worker whose gather target turns `carcass` keeps its gather order and butchers on the next tick (same entity id, no re-issue). A worker chopping the final hit gets retargeted (with every other gatherer/deliverer of that tree via `retarget_gather_node`) to the spawned log pile at the same position, so chop → collect logs is seamless; cargo and phase are preserved.
6. **Gather order validation**: `request_gather` accepts living animals (order = slaughter/hunt), carcasses, trees, logs, stacks, berries, minerals, fish (boat only). Non-workers/enemies/missing nodes still rejected with existing feedback; dead animals are no longer attack targets, carcasses are gather targets.
7. **Combat vs game**: `request_attack`/`_is_enemy_attack_target` accept living game animals (`is_attackable_game()`: live sheep/deer/boar). `_apply_damage_to_entity` routes damage into `ResourceNodeEntity.apply_damage(amount) -> bool` (true when the hit kills). Killing blow → `handle_game_killed(node, true, killer_player_id)` → carcass; attackers of the animal are cleared (`_clear_attackers_of`). Military units deal their normal `attack_damage`; towers do not target animals. Animals cannot be attacked while carcass/regrowing.
8. **Parallel workers**: all mutation goes through the node (`apply_harvest_work` → `{strikes, killed, felled}`, `take`, `apply_damage`); two workers on one animal share hit progress/HP, exactly one call receives `killed=true`; `handle_game_killed` consumes a one-shot pending flag. Two workers on one carcass/log pile sum to at most `remaining`. Boar damage targets the harvester in range as before.
9. **Persistence**: unharvested carcasses and log piles never decay or vanish on their own (only depletion removes them). Berry bushes persist through regrow. Trees are removed only at felling; their `logs` node remains until collected.
10. **Dead animals stop AI**: `advance_behavior` runs sheep wander / deer flee / boar attacks only in `alive`; struck sheep (HP < max) stop wandering; carcasses are inert. Berry regrow ticks in `advance_behavior` while not alive. Carcass/regrow nodes excluded from `get_resource_nodes()` when not alive (bush returns after regrow).
11. **AI compatibility**: AI still selects food nodes (`sheep`/`berry` first, then `deer`, `boar`) and wood nodes (`tree`/`wood`/`logs` via `get_gathered_kind()`); live animals count as available while `is_alive()`, so AI workers naturally slaughter/hunt then butcher; trees count while standing; `logs` count as wood. Workers that finish a carcass/pile and idle are reassigned by the existing loop. Fishing boats remain fish-only.
12. **Failure cases**: invalid/NaN delta ignored; dead/freed nodes guarded by registry checks; missing drop-off keeps cargo (existing); worker death mid-work leaves node progress intact; boar kill removes worker via existing death path; `handle_tree_felled` without yield spawns no pile.

## 4. Entity API additions (`ResourceNodeEntity`)

`get_stage() -> StringName`, `is_live_animal()`, `is_animal_kind()`, `is_carcass()`, `is_attackable_game()`, `requires_harvest_work()`, `awaiting_felling()`, `can_regrow()`, `get_yield_amount() -> int`, `get_harvest_progress() -> float` (0..1 pre-harvest/regrow progress), `get_stage_hits() -> Vector2i` (done, total), `apply_harvest_work(work_seconds: float) -> Dictionary` (`{strikes, killed, felled}`), `apply_damage(amount: float) -> bool` (combat damage → killed?), `begin_regrow() -> bool`, `consume_kill_event() -> bool`, `consume_regrow_event() -> bool`. `get_health()/get_max_health()` = HP for live animals, remaining/max amount otherwise (legacy for trees: wood yield). `get_display_name()` returns "Sheep/Deer/Boar Carcass" in carcass stage; "Log Pile" for `logs`. `get_model_key()`: logs → `resource.wood`; carcass → `resource.<kind>_carcass` (presentation model if present, otherwise primitive carcass fallback). Visual swaps when the stage changes (alive model → carcass fallback/model; berry bush dims while regrowing and restores on regrow).

`SkirmishUnitEntity`: `get_harvest_work_multiplier(kind) -> float`, `retarget_gather_node(node_entity_id: int) -> void`.

## 5. World signals, feedback, EventBus

- `signal tree_felled(node_id: int, world_position: Vector3, variant: StringName)` — unchanged signature; emitted once, before removal, then log pile spawns (`entity_spawned`), then retargeting.
- New `signal animal_killed(node_id: int, kind: StringName, world_position: Vector3, by_combat: bool)`.
- New `signal harvest_strike(node_id: int, kind: StringName, strike_kind: StringName, hits_done: int, hits_total: int, world_position: Vector3)` — one per chop/slaughter/hunt strike batch (chips/impact FX hook).
- New `signal berry_bush_depleted(node_id: int, world_position: Vector3)` and `signal berry_bush_regrown(node_id: int, world_position: Vector3)`.
- Feedback: worker kill → "<Name> slaughtered." (sheep) / "<Name> hunted." (deer/boar) / "Wild Boar slain."; combat kill → "<Name> slain."; berry depleted → "Berry bush picked clean. It will regrow."; regrow → "Berry bush regrown." (to the owner who depleted? no owner → broadcast skipped; feedback only for player-triggered kills; regrow emits signal + EventBus only).
- EventBus topics (fire-and-forget, unknown keys allowed): `harvest_strike` {node_id, kind, stage, hits_done, hits_total, position}, `animal_killed` {node_id, kind, position, by_combat, killer_player_id}, `tree_felled` {node_id, variant, position, log_pile_id, wood_amount}, `berry_bush_depleted` {node_id, position}, `berry_bush_regrown` {node_id, position}.
- World intents/helpers: `request_gather` / `request_attack` (extended targets), `handle_game_killed(node, by_combat, killer_player_id)`, `handle_tree_felled(node) -> ResourceNodeEntity`, `handle_resource_node_depleted(node)` (tree → fell, berry → regrow, else remove).

## 6. Presentation hook notes (not gameplay truth)

- `TreeFellingFxController` already consumes `tree_felled` (3 args) → fall ghost, chips, stump. `BattlefieldVfxController` can subscribe to `harvest_strike` (spawn chips for `strike_kind == &"chop"`, dust/blood-tinted puff for `&"slaughter"`/`&"hunt"`) and `animal_killed` (death puff + hide live model; the node's own visual already switches to the carcass fallback/model) by name, like the tree controller (`_connect_world_signal`).
- Log piles spawn as normal `ResourceNodeEntity` nodes with `get_model_key() == &"resource.wood"` so existing VFX/selection/health bar code works; `get_display_name()` = "Log Pile".
- Carcass visuals: `resource.sheep_carcass` / `resource.deer_carcass` / `resource.boar_carcass` models if registered later; otherwise low-poly flattened primitive fallback (no dependency on presentation assets).
- HUD: selection card can show `get_stage()`-aware display name, live animal HP vs carcass remaining meat, and optional `get_harvest_progress()` bar; EventBus topics feed audio cues/combat log.

## 7. Tests

- `tests/unit/test_harvest_logic.gd` — rule table/yields/stages, display names, `take()` guards, `apply_harvest_work` timing/hits, combat `apply_damage`, regrow timer, no-double-fell, work multiplier, feedback text.
- `tests/integration/test_harvest_world.gd` — sheep slaughter → carcass → butcher → food deposit (auto-continuation, no food before death), tree chop → `tree_felled` + logs spawn → collect → wood deposit (no wood before felling, single pile), combat kill (militia kills sheep → carcass → worker butchers), deer/boar hunting (boar fights back, carcass after kill), berry pick → regrow → pick again, fish/ore deplete & remove, parallel workers safe/no double yield, AI wood + food runs with new semantics, persistence.
- Legacy updates only where gather semantics genuinely changed: `tests/unit/test_tree_chopping.gd` tree `take()` case → standing tree yields nothing, chop fells; `test_skirmish_world.gd` AI 12 s snapshot (first log-pile wood deposit lands after the 12 s mark, banked wood asserted by 24 s; initial layout unchanged); `test_visibility_culling_runtime.gd` off-screen gather scenario waits through chop + collection and pans farther outward for the culler's conservative unit sphere (see `docs/integration/harvest_logic.md` §6).
