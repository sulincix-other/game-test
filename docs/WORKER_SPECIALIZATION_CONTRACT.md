# Worker Specialization — Addendum to ROSTER_DRILL_CONTRACT

User request: diversify workers & soldiers; **after Workers are produced they can be specialized in a field** (e.g. Farmer worker, Miner worker). When specialized, that specialty's work is done **faster than generic workers** (and faster than other specializations at that task). Soldier variety comes from the 10 new units in `docs/ROSTER_DRILL_CONTRACT.md`.

## Content (data-driven, owned by Agent A)

- `scripts/domain/content/worker_specialization_definition.gd` (`class_name WorkerSpecializationDefinition extends Resource`):
  - `specialization_id: StringName`, `display_name: String`, `description: String`
  - `bonus_resources: Array[StringName]` (resource kinds whose gather rate gets the multiplier)
  - `gather_rate_multiplier: float = 1.0`, `build_speed_multiplier: float = 1.0` (valid 0.5..5.0)
  - `wood_cost: int = 0`, `stone_cost: int = 0`, `gold_cost: int = 0` (authored 0 = free; validated >= 0)
  - `validate() -> PackedStringArray`, `is_valid()`, `get_cost() -> Dictionary`, `get_bonus_summary() -> String`
- `data/worker_specializations/farmer.tres`, `miner.tres`, `builder.tres`:
  - `worker.farmer` — "Farmer", "Cultivates timber groves: gathers wood 60% faster.", `bonus_resources = [&"wood"]`, `gather_rate_multiplier = 1.6`, `build_speed_multiplier = 1.0`, costs 0.
  - `worker.miner` — "Miner", "Works quarries and mines: gathers stone and gold 60% faster.", `bonus_resources = [&"stone", &"gold"]`, `gather_rate_multiplier = 1.6`, `build_speed_multiplier = 1.0`, costs 0.
  - `worker.builder` — "Builder", "Leads construction crews: builds 80% faster.", `bonus_resources = []`, `gather_rate_multiplier = 1.0`, `build_speed_multiplier = 1.8`, costs 0.
- `SkirmishContentRegistry`: add `SPECIALIZATION_FILES` for the 3 `.tres`; `get_worker_specialization_definitions() -> Dictionary`, `get_worker_specialization_definition(id)`, `get_worker_specialization_ids() -> Array[StringName]` (validate like units/buildings; id must match `specialization_id`).
- Generic `unit.worker` stats/training unchanged (Campfire trains generic workers; workers are specialized afterwards, one-time, free in authored data but cost check stays if data sets costs).

## Entity changes (`skirmish_unit_entity.gd`)

- `apply_specialization(def: WorkerSpecializationDefinition) -> bool` (only worker, alive, not already specialized; stores def, refreshes accessory visual).
- `get_specialization() -> StringName` (`&""` when generic), `get_specialization_definition()`.
- `get_effective_gather_rate(resource_kind: StringName) -> float`: base `definition.gather_rate` × tech gather multiplier (see below) × (`def.gather_rate_multiplier` if `def.bonus_resources.has(resource_kind)` else 1.0).
- `get_effective_build_power() -> float`: `definition.build_power` × tech build multiplier × spec `build_speed_multiplier`.
- `get_display_name()` returns specialization `display_name` ("Farmer"/"Miner"/"Builder") when specialized, else definition name.
- Optional tech hooks for phase-2 integration: `set_economy_multipliers(gather_rate_multiplier: float, build_speed_multiplier: float)` (defaults 1.0) used inside the two getters above.
- Visual gear: under `VisualRoot` add/replace a child `SpecializationGear` (Node3D) with a distinct primitive accessory per spec: Farmer = straw hat (golden cylinder), Miner = dark helmet + small yellow lamp, Builder = wooden mallet/plank. Readable at RTS zoom, primitive meshes only, team colors kept, no gameplay effect; generic worker has no gear. Tests check node existence/name and that applying a spec changes it.

## Worker service changes

- Harvest tick uses `unit.get_effective_gather_rate(node.resource_kind)` instead of `definition.gather_rate`.
- Build tick uses `unit.get_effective_build_power()` instead of `unit.definition.build_power`.

## SkirmishWorld API (owned by Agent A)

- Load specializations in `_init` from registry. Signal `worker_specialized(worker: SkirmishUnitEntity, specialization_id: StringName)`.
- `get_worker_specialization_definition(spec_id) -> WorkerSpecializationDefinition`, `get_worker_specialization_ids() -> Array[StringName]`, `get_worker_specializations() -> Dictionary`.
- `can_specialize_worker(player_id: int, worker_entity_id: int, specialization_id: StringName) -> Dictionary` -> `{"ok": bool, "reason": StringName}`; `request_specialize_worker(...) -> Dictionary` same shape. Validation order: match live else `&"match_over"`; worker exists/alive/owned else `&"not_owner"`; `worker.is_worker()` else `&"not_worker"`; known spec id else `&"unknown_specialization"`; `worker.get_specialization().is_empty()` else `&"already_specialized"`; optional cost affordable else `&"not_enough_resources"`. Success: spend cost if any, `worker.apply_specialization(def)`, emit `worker_specialized`, feedback `"Worker specialized as <Name>."`, return ok. No population change; instant.
- Specialization persists through gather/build orders; specialized workers can still perform all tasks at generic speed (Farmer still mines at 0.8/s, etc.).
- Stats via `get_effective_gather_rate` / `get_effective_build_power` automatically reflect specialization; direct tests should show Farmer wood rate 1.28/s vs generic 0.8/s and Miner stone/gold 1.28/s vs 0.8/s, Builder build_power 1.8 vs 1.0 (and faster completion).

## AI use (Agent A, intent-only)

`SkirmishAiController` specializes its own workers deterministically via `request_specialize_worker`, keeping ≥2 workers (never specializes a worker that is the only one available for something; specialization is free and does not remove the worker): e.g. first worker → `worker.miner`, second → `worker.farmer`, next workers alternate/builder (`worker.builder` when it has fewer than 1 builder and ≥3 workers, then alternate farmer/miner). Prefer gathering nodes matching specialty: miner → stone/gold nodes, farmer → wood nodes; builder → unfinished own building if any, else wood. AI decision tick should specialize within the first few seconds of the match. Existing AI test still passes; add assertion that AI workers end up specialized and production continues.

## Presentation / HUD (presentation owner, after core lands)

- `SkirmishHud`/`SkirmishMatch`: when selection includes an own generic (unspecialized) Worker, show a **Specialize** button row (Farmer / Miner / Builder) with bonus summary text (e.g. `Farmer · +60% wood`, `Miner · +60% stone & gold`, `Builder · +80% build speed`); clicking calls `world.request_specialize_worker(1, first_selected_worker.entity_id, spec_id)` and toasts accept/reject. When a specialized worker is selected, hide/disable specialize buttons and show its profession + effective rates in the selection card (e.g. `Worker · Farmer`, `Wood 1.28/s · Stone 0.80/s · Gold 0.80/s`, `Build 1.8x`). Layout at 1600x900 must not overlap existing HUD cards (place in the selection/bottom panel; scroll if needed).
- Public getters for tests: `get_specialize_buttons() -> Array[Button]` (or Dictionary spec_id→Button) with metadata `specialization_id`, and format helpers in `SkirmishHudFormat` (specialization summary/effective rate text) with unit tests.
- HUD must keep existing Train buttons and Drill buttons (from ROSTER_DRILL_CONTRACT) working; selecting a building still shows training, selecting a worker shows Drill + Specialize.

## Tests to add (Agent A)

- Definitions: all 3 specialization `.tres` load/validate; bonus summaries; registry ids; invalid cases (bad id, empty name, negative cost, multiplier out of range, unknown bonus resource).
- Integration (`tests/integration/test_skirmish_world.gd` or new `tests/unit/test_worker_specialization.gd` + world tests): `can/request_specialize_worker` rejection matrix (`match_over`, `not_owner`, `not_worker` for soldier and building, `unknown_specialization`, `already_specialized`, optional cost `not_enough_resources` with synthetic spec or unit test of cost path); success sets specialization, emits `worker_specialized`, feedback, does not change population; Farmer gathers wood measurably faster than generic (e.g. same elapsed time yields more wood; effective rate 1.28 vs 0.8), still gathers stone/gold at generic rate; Miner stone and gold faster, wood generic; Builder completes a building faster than generic (compare two identical sites or progress per tick 1.8x); specialized worker still can gather and build; Drill worker consumption on a specialized worker still works (carried resources returned, entity removed); AI workers get specialized during an AI run and AI still builds/trains/attacks; direct train of generic worker at Campfire still works.

## Validation

```
timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import
timeout 200 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_tests.gd
```
