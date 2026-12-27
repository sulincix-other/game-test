# Tree Chopping & Starter Wood Stacks Contract

User request (TR): "odun için ağaçlar kesilsin. odun stackleri bonus olarak başta az olarak verilebilir."
→ Wood is now obtained mainly by workers chopping standing **trees** (which actually get felled and removed). Old log-pile wood nodes stay only as small **starter bonus stacks** near each spawn. Executes inside the frontier core pass (naval/water + resource variety) and `MapGenerator`; presentation (felling animation + stump) follows in animation/FX and models passes.

## Resource kinds amendment (9 total)

`ResourceNodeEntity` kinds: `wood` (display "Wood Stack"), `tree` (display "Tree"), `stone`, `gold`, `berry`, `sheep`, `deer`, `boar`, `fish`.

- New helper `get_gathered_kind() -> StringName`: `tree` → `&"wood"`; every other kind → `resource_kind`. Worker harvest/delivery/AI/dropoff logic MUST key off `get_gathered_kind()` (carried kind = gathered kind, deposit = gathered kind, dropoff = gathered kind).
- `is_fellable() -> bool` → `resource_kind == &"tree"`.
- Selection radius: `tree` 1.1; `wood` 1.4 (unchanged); others per resource contract.
- Model keys: `resource.tree` (standing choppable tree, provided by models agent; factory falls back gracefully if missing), `resource.stump` (cosmetic only, built by presentation), `resource.wood` stays the small log-pile stack.
- Worker gather rates: `tree` uses the `wood` rate (farmer specialization ×1.6 applies to `tree` and `wood`; miner only stone/gold; fishing boat only `fish`; land workers never gather `fish`; fishing boat never gathers `tree`/`wood` → `wrong_worker`).
- Health API unchanged: tree `get_health()/get_max_health()` = remaining/max wood (`get_display_name()` = "Tree").

## Tree felling semantics (core)

- Trees are static wood nodes; amount per tree **150–190** wood. Worker chops continuously as with other nodes; each harvest tick removes wood from the node.
- When a tree's remaining amount reaches 0 and the node is depleted/removed, `SkirmishWorld` emits a new signal **before** removing the node:
  `signal tree_felled(node_id: int, world_position: Vector3)`
  exactly once per felled tree (at the node's global position, y = ground height). The node is then removed through the existing `handle_resource_node_depleted` path (selection clears, entity_removed fires, workers re-task/deliver as usual). Non-tree nodes never emit `tree_felled`.
- No felling timer/blocking in core; presentation owns the fall animation + stump (`resource.stump`) + wood-chip burst (animation/FX pass extends `BattlefieldVfxController`/scene wiring; stump is decorative only, never selectable, no collision, cleared on restart).
- `get_resource_nodes()` returns both `tree` and `wood` nodes as before.
- Optional world helper `get_tree_nodes() -> Array[ResourceNodeEntity]` (kind `tree`).

## Map layout amendment (MapGenerator + legacy fallback layout)

Replaces the old "6 wood nodes" entry of `docs/RESOURCE_VARIETY_CONTRACT.md`:

> **SUPERSEDED by `docs/FOREST_AND_SCALE_CONTRACT.md`:** trees now form 3 forest zones with 24 choppable trees total and 4 species variants (`resource.tree_pine/oak/birch/maple`); total nodes 55; `tree_felled` signal gains a 3rd `variant: StringName` arg. The old 16-tree/4-grove layout below is historical; chopping semantics, felling signal, starter stacks and AI rules stand.

- **Choppable tree groves: 16 `tree` nodes = 4 groves × 4 trees.** Groves are biome-aware forest/edge clusters (reuse/expand the wood placement zones; deterministic per seed). Within a grove, trees sit 2.4–3.0 m apart around the grove center (grove radius ≈ 2.6–3.4 m). All trees on dry land (`not is_water`), inside playable bounds inset 1.2 m, not inside ridge peak core/pass pinch, ≥ 6 m from either spawn, ≥ 2.2 m from any other node. Guarantee: at least 1 grove (4 trees) within 18 m of each spawn for early pacing; remaining groves contest mid/edges. Amount per tree 150–190 (seed-derived).
- **Starter wood stacks: 4 `wood` nodes (2 near each spawn).** Small bonus piles positioned 4.5–8.5 m from the respective spawn, dry land, ≥ 2.2 m from other nodes, inside bounds, roughly toward the nearest grove; amount **110–140** each.
- All other counts/kinds per resource contract: stone 4, gold 4, berry 4, sheep 6, deer 4, boar 2, fish 3. Total nodes = 16 + 4 + 4 + 4 + 4 + 6 + 4 + 2 + 3 = **47**.
- Legacy `NODE_LAYOUT` fallback in `skirmish_world.gd` updates to the same semantic shape (16 tree groves, 4 small wood stacks, other kinds per contract) so non-generated fallback maps still chop trees. Old tests asserting `wood` count 6 / total 14 are updated to the new layout semantics (keep assertions meaningful).

## AI

- AI wood gathering selects living nodes with `get_gathered_kind() == &"wood"` (trees + stacks); early workers may use starter stacks, then groves. Workers re-task across trees as groves deplete (existing depleted-node retargeting must work for `tree`). AI never sends fishing boats to trees/stacks; with no wood nodes left it stops assigning wood gatherers gracefully.

## Tests (add to frontier core tests, e.g. `tests/unit/test_tree_chopping.gd` + `tests/integration/test_tree_chopping_world.gd`)

- `tree` kind: display name "Tree", `get_gathered_kind() == &"wood"`, `is_fellable()`, selection radius 1.1, amount 150–190 in layout; `wood` stack display "Wood Stack", amount 110–140.
- Worker assigned to a tree: moves to tree, chops (remaining drops), carries kind `&"wood"`, delivers to Campfire (wood total increases), farmer specialization ×1.6 applies to tree harvesting; tree depletes at 0 → `tree_felled(node_id, position)` emitted exactly once (position ≈ node xz), node removed, `entity_removed` fired, worker delivers remainder then stops/re-tasks; no `tree_felled` for stone/wood/depleted non-trees.
- Fishing boat `request_gather` on a tree rejected (`wrong_worker`, feedback), land worker on fish rejected (existing).
- Layout (generated + authored map): 16 trees in 4 clusters of 4 (pairwise cluster radius ≤ 4.5 m, ≥ 1 grove within 18 m of each spawn, all dry/in bounds/not in water), 4 `wood` stacks each within 8.5 m of a spawn (2 per spawn), spacing ≥ 2.2 m from any other node, totals 47 nodes, deterministic per seed.
- AI: deterministic run assigns workers to wood sources (tree or stack) and wood total increases; no errors after a grove is exhausted.
- Update existing resource/map tests for new counts/kinds. Full suite + `--import` green.

## Ownership

Core (frontier pass): `scripts/entities/skirmish/resource_node_entity.gd`, `scripts/application/services/{skirmish_world,skirmish_worker_service}.gd`, `scripts/ai/skirmish_ai_controller.gd`, `scripts/domain/maps/map_generator.gd`, tests. Models follow-up: `resource.tree` + `resource.stump` models, factory keys (STRUCTURE_KEYS 29→31, total 74), gallery + tests. Animation/FX follow-up: tree felling animation, chips, stump persistence in `BattlefieldVfxController` (after HUD pass 3a wiring lands). HUD follow-up: `resource.tree` icon + minimap dots for tree nodes/water. Env follow-up: optional forest dressing around groves (non-colliding, no logic).
