# Harvest Logic Integration Notes

Companion to `docs/HARVEST_LOGIC_CONTRACT.md` (rules/API source of truth). This note lists what
other systems can observe and what (if anything) they need to do. Core gameplay lives in
`ResourceNodeEntity`, `HarvestState`, `SkirmishWorkerService` and `SkirmishWorld`; nothing below is
gameplay truth.

## 1. What changed in the simulation

| Area | Change |
|---|---|
| Sheep / deer / boar | Start `alive` with HP (30 / 40 / 80); worker gather order = slaughter/hunt strikes; combat damage also kills (`request_attack` accepts live game). At 0 HP the **same entity** becomes a `carcass` (`STAGE_CARCASS`, still `is_alive()`, selectable, butcherable). Carcass keeps the full meat yield (110 / 150 / 200 → `food`). |
| Trees | Start `standing` (`STAGE_STANDING`); `take()` yields 0. Chop strikes (pine 6 / oak 8 / birch 5 / maple 7 hits @ 0.75 s) move the tree to `felled`; the world emits `tree_felled`, removes the tree and spawns a `logs` node ("Log Pile", `model_key = resource.wood`, selection radius 1.4) at the fall ground position carrying the full species yield. Every gatherer of the tree is retargeted to the new pile. |
| Berry bushes | Picked directly; at 0 they stay in the world as `regrowing` for 45 s (not selectable, hidden from `get_resource_nodes()`, dimmed visual), then return to `intact` with full berries. |
| Starter wood stacks, stone, gold, fish | Unchanged (`intact`, direct `take()`); `iron` is supported by the rule table/display ("Iron Vein") with no layout node yet. |
| Added kind | `logs` ("Log Pile") at runtime only; initial layout (55 nodes) and all yields are unchanged. |

## 2. Signals on `SkirmishWorld`

Existing, signature unchanged:
- `tree_felled(node_id: int, world_position: Vector3, variant: StringName)` — emitted once, before
  the tree node is removed; `TreeFellingFxController` already consumes it (fall ghost, chips,
  stump). The log pile is spawned right after (`entity_spawned`), so FX should keep keying on
  `tree_felled`, not on removal.

New:
- `harvest_strike(node_id: int, kind: StringName, strike_kind: StringName, hits_done: int, hits_total: int, world_position: Vector3)`
  — one per chop/slaughter/hunt strike batch; `strike_kind` is `&"chop"`, `&"slaughter"` or
  `&"hunt"`. `hits_done`/`hits_total` come from the node's current stage (after a killing blow the
  node is already `carcass`, and `hits_done == hits_total`).
- `animal_killed(node_id: int, kind: StringName, world_position: Vector3, by_combat: bool)` — once
  per animal, after the node already switched to its carcass stage. `kind` is `sheep`/`deer`/`boar`.
- `berry_bush_depleted(node_id: int, world_position: Vector3)` — bush entered `regrowing` (entity
  stays registered).
- `berry_bush_regrown(node_id: int, world_position: Vector3)` — bush is pickable again.

Removal still goes through `entity_removed(entity_id)` (carcass eaten, log pile collected, ore
mined, fish netted); a tree also emits `entity_removed` when felled, followed by `entity_spawned`
for the log pile.

## 3. EventBus topics (fire-and-forget)

Published by `SkirmishWorld` (payload dictionaries):

| Topic | Payload |
|---|---|
| `tree_felled` | `node_id`, `variant`, `position`, `log_pile_id`, `wood_amount` |
| `harvest_strike` | `node_id`, `kind`, `stage`, `strike_kind`, `hits_done`, `hits_total`, `position` |
| `animal_killed` | `node_id`, `kind`, `position`, `by_combat`, `killer_player_id` |
| `berry_bush_depleted` | `node_id`, `position` |
| `berry_bush_regrown` | `node_id`, `position` |

Topics are optional for listeners; no existing subscriber is required for gameplay.

## 4. Presentation hooks (optional, no core edits needed)

- **VFX (`BattlefieldVfxController`)**: connect by signal name with the existing
  `_connect_world_signal(&"harvest_strike", ...)` / `&"animal_killed"` pattern. Suggested: chips
  for `strike_kind == &"chop"`, small dust/blood puff for `&"slaughter"`/`&"hunt"`, death puff on
  `animal_killed`. Hits may arrive from off-screen harvesters; the VFX controller's own
  visibility hook already skips off-screen effects.
- **Tree felling**: `TreeFellingFxController` needs no change (`tree_felled` 3-arg contract kept).
  `_last_felled_variant` is still set from the felled tree for existing tests.
- **Models**: `ResourceNodeEntity.get_model_key()` returns `resource.wood` for `logs` and
  `resource.<kind>_carcass` for carcasses. Unknown keys fall back to built-in low-poly primitives
  (`PlaceholderModelFactory.is_known_key` is checked before calling), so no new assets are required;
  registering `resource.sheep_carcass` / `resource.deer_carcass` / `resource.boar_carcass` later
  upgrades the look automatically. The entity swaps/rebuilds its visual when the stage changes
  (live model → carcass, standing tree → felled stub, berry bush dims while regrowing and restores
  on regrow).
- **HUD / selection cards**: read `get_display_name()` ("Sheep Carcass", "Deer Carcass", "Boar
  Carcass", "Log Pile"), `get_stage()`, `get_harvest_progress()` (0..1 chop/slaughter/regrow
  progress) and `get_stage_hits()`. `get_health()`/`get_max_health()` show remaining HP for a
  **living** animal and remaining/max yield for everything else (carcasses, trees, bushes, stacks,
  ore, fish) — legacy health-bar behaviour is preserved for all non-living-animal nodes.
- **Selection / input / culling**: live animals, carcasses, trees (while standing) and log piles
  are selectable and appear in `get_selectables()` / `get_resource_nodes()` while `is_alive()`.
  Regrowing bushes, felled trees awaiting removal and fully depleted nodes are not selectable and
  are excluded from `get_resource_nodes()`, so culling, AI and selection ignore them. A depleted
  carcass/pile is removed from the registry like legacy nodes.
- **Feedback lines**: worker kill → `"Sheep slaughtered."`, `"Deer hunted."`, `"Wild Boar slain."`;
  combat kill → `"Sheep slain."` / `"Deer slain."` / `"Wild Boar slain."`; combat targeting a live
  animal is now allowed (invalid-target feedback: `"Select an enemy unit, building or wild animal to
  attack."`); berry bush picked clean → `"Berry bush picked clean. It will regrow."` (to the
  harvesting player). Regrow is signal/EventBus-only.

## 5. Systems that need no changes

- **AI (`SkirmishAiController`)**: keeps selecting `sheep`/`berry`/`deer`/`boar` and
  `tree`/`wood`/`logs` via `is_alive()` + `get_gathered_kind()`; workers auto-continue from
  slaughter/hunt to butchering and from felling to the spawned log pile.
- **Map generation**: layout/yields unchanged; `logs` only appears at runtime after a felling.
- **Network/save**: node kind is still `tree`/`sheep`/...; new state is derived on load from the
  existing amount (animals start alive, trees standing, stacks/ore intact). Unharvested carcasses
  and log piles persist until depleted.

## 6. Test notes

- `tests/integration/test_visibility_culling_runtime.gd` was adjusted for the new semantics: its
  off-screen gather scenario now targets a standing tree (relocated to a deterministic off-screen
  spot when the current map layout keeps all trees in the camp-side view), waits through chop +
  collection before checking parity, and the animation test pans the camera farther outward so the
  culler's conservative unit sphere (radius 3.28 m + 2.5 m margin) classifies the worker as
  off-screen. No production culling code changed.
- New suites: `tests/unit/test_harvest_logic.gd`, `tests/integration/test_harvest_world.gd`.
