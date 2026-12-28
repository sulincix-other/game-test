# Worker-Tended Field (`building.field`, "Field")

Source contract: `docs/FIELD_PLOT_CONTRACT.md` (user request TR: "kaynak üretimi için tarla
ekle. işçiler tarlada yiyecek üretsin. tarlanın kapasitesi bittiğinde odun harcanarak
otomatik yenilensin.").

The Field is a new buildable, worker-driven food building. Workers assigned to a completed
Field harvest food directly from its finite store into their normal carry/deliver loop
(nearest food drop-off, e.g. Campfire). When the store hits 0 the owner automatically spends
20 wood to replant it — immediately if affordable, otherwise on the first world tick wood is
available — and after a 12 s regrow timer the Field refills to 150 food. `building.farm`
(passive food, upgrade source for Mill; rate later tuned to 0.35 food/s, Mill 0.6 food/s) is a separate building and is **not** a field.

## Data — `data/buildings/field.tres`

| Property | Value |
|---|---|
| `building_id` / `display_name` / `model_key` | `building.field` / `Field` / `building.field` |
| `max_health` / `footprint` | `240.0` / `Vector2(3.0, 2.6)` |
| Costs | wood `50`, stone/gold/food/iron/mana `0` |
| `build_time_seconds` | `10.0` |
| Other flags | `buildable true`, `blocks_movement false`, `dropoff_kinds []`, `trains []`, `requires_water false`, `upgrades_to ""`, zero damage/range/heal/income/population bonus |
| `field_food_capacity` | `150` |
| `field_renew_wood_cost` | `20` |
| `field_renew_seconds` | `12.0` |

- `BuildingDefinition` (`scripts/domain/content/building_definition.gd`) adds
  `@export_range(0, 10000, 1) field_food_capacity`, `@export_range(0, 10000, 1)
  field_renew_wood_cost`, `@export_range(0.0, 600.0, 0.5) field_renew_seconds`, and
  `is_field() -> bool` (`field_food_capacity > 0`).
- `validate()` rejects negatives with named messages (`field_food_capacity must not be
  negative.`, `field_renew_wood_cost must not be negative.`, `field_renew_seconds must not be
  negative.`); with capacity > 0 both renewal values must be > 0 (`... must be greater than
  zero when field_food_capacity is positive.`); with capacity == 0 both must stay 0 (`... must
  be zero when field_food_capacity is zero.`).
- Registry: `SkirmishContentRegistry.BUILDING_FILES` inserts `&"building.field"` between farm
  and mill (34 buildings = 30 shared + 4 nation; 26 global buildable). `data/ages/outpost.tres`
  appends `&"building.field"` to `unlocked_buildings` (Outpost unlocks 10 buildings; cumulative
  10 / 18 / 27 / 30).
- Farmer synergy: `data/worker_specializations/farmer.tres` appends `&"farm"` to
  `bonus_resources` and updates the description to `"Forages and harvests: tends fields and
  gathers wood, berries and wild/domestic animals 60% faster."`. `&"farm"` was added to
  `WorkerSpecializationDefinition.VALID_RESOURCE_KINDS`; `get_bonus_summary()` still returns
  `"+60% wood"`.

## Pure rules — `scripts/domain/economy/field_state.gd` (`class_name FieldState`)

Constants: `WORK_KIND &"farm"`, `STATE_READY &"ready"`, `STATE_DEPLETED &"depleted"`,
`STATE_RENEWING &"renewing"`.

| Method | Behavior |
|---|---|
| `configure(definition) -> bool` | Binds capacity / wood cost / regrow seconds; false and reset for null or non-field definitions. Non-finite or negative `field_renew_seconds` is sanitized to `0.0` (instant refill on the next advance). |
| `reset_for_construction()` | remaining 0, state depleted, timer 0 (state left after `configure`). |
| `fill()` | remaining = capacity, state ready, timer 0. |
| `take(amount) -> int` | Only from ready; clamps to remaining, reaching 0 flips to depleted; returns the taken amount. |
| `begin_renew() -> bool` | Only depleted → renewing, elapsed 0. |
| `advance(delta) -> bool` | Only renewing; non-finite/negative delta ignored; returns true on the tick elapsed reaches `renew_seconds` and calls `fill()`. |
| Getters | `get_state()`, `get_remaining()`, `get_capacity()`, `get_renew_wood_cost()`, `get_renew_seconds_left()` (seconds only while renewing, else 0.0), `get_renew_progress()` (0 depleted, 0..1 renewing, 1.0 ready), `is_ready()`, `is_depleted()`, `is_renewing()`. |
| `get_snapshot() -> Dictionary` | `state`, `remaining`, `capacity`, `renew_seconds_left`, `renew_seconds_total`, `renew_progress`, `renew_wood_cost`. |

The class is presentation-free and never touches inventories; `SkirmishWorld` owns spending,
timers and events.

## Entity + world — `building_entity.gd`, `skirmish_world.gd`

`BuildingEntity`:
- `_field_state: FieldState`; `is_field() -> bool`, `get_field_state() -> FieldState`,
  `ensure_field_state(ready: bool) -> void` (fields only; non-fields clear it), `apply_field_visual(state: StringName) -> void`.
- `apply_field_visual` recursively toggles model child groups `FieldCrops` (visible when ready)
  and `FieldStubble` (visible when not ready) anywhere under `_visual_root`; re-applied after
  `_ensure_visuals` and `_rebuild_visuals`; `complete_upgrade` clears/rebuilds then re-inits
  field state for the new definition.

`SkirmishWorld`:
- Signals: `field_depleted(building)`, `field_renew_started(building, wood_spent)`,
  `field_renewed(building)`.
- `_spawn_building` calls `ensure_field_state(constructed)` and applies the visual for fields;
  `handle_building_completed` fills the field to 150, swaps the visual and clears the
  depletion-notified guard.
- `advance(delta)` runs `_tick_fields(delta)` right after `_tick_income(delta)` (before unit
  ticks). `_tick_fields` skips non-fields/unfinished/dead buildings: depleted → auto-replant if
  the owner's inventory can spend `{"wood": 20}`; renewing → `advance(delta)` and on completion
  refresh the visual, emit `field_renewed` + EventBus, feedback `"%s renewed: %d food ready."`.
- `_try_start_field_renew(building, field_state)` spends wood atomically (refunds if
  `begin_renew()` fails), swaps the visual, emits `field_renew_started`, publishes EventBus
  `&"field_renew_started"` (`building_id, entity_id, player_id, position, wood_spent`), and
  gives feedback `"Spent %d wood to replant the %s."`. It is silent when wood is unaffordable,
  so broke owners are never spammed per tick.
- `handle_field_depleted(building, _player_id)` guards alive/field/depleted and de-duplicates
  via `_field_depletion_notified` (erased on renewal completion, building completion and
  death): applies the visual, emits `field_depleted`, publishes EventBus `&"field_depleted"`
  (`building_id, entity_id, player_id, position, capacity, renew_wood_cost`), gives feedback
  `"Field harvested clean. Replanting for %d wood…"` when affordable or `"Field exhausted. Not
  enough wood to replant (needs %d wood)."` (error) otherwise, then immediately attempts
  `_try_start_field_renew`.
- `request_work_field(player_id, worker_ids, building_entity_id) -> bool`: live match; alive
  own constructed field; renewing → feedback `"The field is being replanted."`; depleted →
  `"The field is exhausted: %d wood is needed to replant it."`; rejects empty selections,
  non-workers (`"Only workers can tend fields."`) and naval workers (`"Ships cannot tend
  fields."`); on success cancels conversions and calls `worker_service.assign_field(worker,
  building)`.
- `get_field_state(building_entity_id) -> Dictionary`: `FieldState.get_snapshot()` plus
  `entity_id` and `player_id`; empty for unknown/non-field/destroyed entities.

EventBus topics: `&"field_depleted"`, `&"field_renew_started"`, `&"field_renewed"` (all carry
`building_id`, `entity_id`, `player_id`, ground `position`; depleted also `capacity` and
`renew_wood_cost`; started also `wood_spent`; renewed also `remaining`, `capacity`).

## Worker loop — `scripts/application/services/skirmish_worker_service.gd`

- `assign_field(unit, building)` calls `unit.order_gather(building.entity_id)`, reusing the
  existing gather/deliver task, phases, carry capacity, HUD and animation.
- `_tick_gathering`: when the target is not a resource node and is a living, constructed, own
  field, `_tick_field_gathering` runs. Otherwise the existing stop/deliver behavior is kept.
- `_tick_field_gathering`: leaves (delivers carried cargo) when the field is not ready/empty;
  delivers first when carrying another kind; walks to within
  `building.get_footprint_radius() + 0.45`; harvest rate =
  `unit.get_effective_gather_rate(&"farm") * world.get_nation_gather_multiplier(owner, &"farm")`
  (generic Worker base 0.8/s, Farmer ×1.6 = 1.28/s); accumulates harvest, clamps to carry room
  and field remaining, moves food into carried `&"food"`, and calls
  `world.handle_field_depleted` only when its take brings remaining to 0. Carried full →
  delivers to the nearest food drop-off; field emptied mid-swing → delivers carried cargo.
- `_tick_delivery`: after depositing, resumes `order_gather(field)` while the field is a ready
  own field with food left; otherwise stops.

## Input, HUD and icons

- `skirmish_input_controller.gd` (`handle_command`): right-clicking an own constructed field
  with own workers selected (and no soldiers-only selection) calls
  `_request_work_field(worker_ids, target)` → `world.request_work_field`, success feedback
  `"Workers sent to tend the %s."`, failure fallback `"Those Workers cannot tend that field."`
  (the world may already have emitted a specific reason). The branch sits before the
  under-construction `_request_assign_build` branch, so unfinished sites still accept builders.
- `skirmish_match.gd` `_building_status_text` appends `_field_status_line` for field
  definitions of constructed buildings using `_world_call(&"get_field_state", [entity_id])`:
  ready → `"Field: 120/150 food  ·  Right-click with Workers to tend"`; renewing →
  `"Field: replanting 7s (−20 wood)  ·  0/150 food"` (seconds rounded up); depleted →
  `"Field: exhausted — needs 20 wood to replant  ·  0/150 food"`. Existing status/HP/trains
  lines are unchanged.
- `skirmish_hud_icons.gd`: `&"building.field"` is registered in the building icon key list and
  `_draw_expansion_building` draws tilled furrows, golden wheat stalks and a team-blue gate
  banner so the build bar gets a dedicated icon.
- `skirmish_hud_format.gd`: `&"building.field"` appended to `BUILDING_ORDER` and
  `BUILDING_DISPLAY_NAMES` (`"Field"`).
- `content_gallery.gd` / `content_gallery.tscn`: `BUILDING_ORDER` includes field after farm,
  `ROW_BUILDINGS_4` now holds 9 models, subtitle reads `119 project-owned primitive placeholder
  models` (119 keys = 72 characters + 47 structures; 34 buildings).

## Model — `scripts/presentation/content/field_structure_factory.gd`

`class_name FieldStructureFactory extends RefCounted`, `static func build() -> Node3D`.
Primitive-only via `PlaceholderPalette`; root `FieldStructureModel`; grounded at y = 0,
centered, front +Z. `PlaceholderModelFactory` adds `&"building.field"` to `STRUCTURE_KEYS` /
`DISPLAY_NAMES` and dispatches `build_structure_model(&"building.field")` to this factory.

- Bounds **3.18 × 3.11 × 2.63 m** (W×H×D), **141 meshes** — inside footprint 3.0 × 2.6 + 0.25 m
  overhang, inside the 5..145 mesh and 2.8–7.6 m building height bands.
- Contents: tilled dark-soil bed with four furrow rows; 5 × 4 golden wheat stalks (Stalk +
  GrainHead) in group `FieldCrops`; short thatch stubble + green seedlings in group
  `FieldStubble` (`visible = false` by default); split-rail fence with a front gate gap and
  capped gate posts; scarecrow (burlap head, straw hat with team-blue band, team-blue patched
  tunic, pennant) at the back-left bed corner; 3.05 m team-blue gate banner on the right gate
  post with swallow-tail pennant; water barrel with bucket; seed sacks with spilled grain;
  leaning hoe.
- Runtime visual contract: `BuildingEntity.apply_field_visual` shows `FieldCrops` when ready
  (full golden wheat) and `FieldStubble` when constructing / depleted / renewing (bare furrows
  with cut stubble and seedlings).

Screenshots (captured from `res://scenes/bootstrap/building_review.tscn --building=field`):
- `/tmp/opencode/building_review/field_model.png` — three-quarter view (wheat ready).
- `/tmp/opencode/building_review/field_model_front.png` — front view (wheat ready, gate gap,
  scarecrow, gate banner, barrel, bucket, sacks, hoe).
- `/tmp/opencode/building_review/field_model_stubble.png` — temporary `FieldStubble` variant
  capture (crops hidden, stubble + seedlings shown); the toggle was reverted afterwards.

Verdict: clean low-poly silhouette, distinct from Farm/Mill (tall blue gate banner reads at RTS
zoom), no floating or clipping meshes, crops default visible and stubble default hidden.

## Tests

- New `tests/unit/test_field_state.gd` (7 tests): `field.tres` contract values, passive farm is
  not a field, negative/zero/inconsistent renewal validation messages, configure/reset,
  take/deplete-once, renew lifecycle + snapshot + second cycle, non-finite/negative defensive
  tuning.
- New `tests/integration/test_skirmish_field.gd` (7 tests, real `SkirmishWorld` on
  `TestValleyMap`): build + completion + visual swap + snapshot keys; `request_work_field`
  validation + feedback; worker walk/harvest/deliver/resume; depletion → wood auto-spend →
  12 s renewal → signals/EventBus/feedback/visuals → re-order harvesting; broke owner stays
  depleted without spam then auto-renews on the next tick when wood arrives; destruction during
  renewal spends no more wood and stops workers; two workers share one field to exactly 150 food
  with the Farmer harvesting 1.6× the generic worker.
- Updated `tests/unit/test_worker_specialization.gd` (farmer description, `bonus_resources`
  adds `&"farm"`, applies-to-farm and compact label `"+60% wood"`).
- Updated shared count expectations: `test_content_models.gd` (119 keys, 47 structures, 34
  buildings, field footprint/height/mesh checks, gallery 124 label rects, subtitle), `test_ages.gd`,
  `test_skirmish_ages.gd`, `test_roster_expansion.gd`, `test_skirmish_definitions.gd`,
  `test_progression_conditions.gd` (unlocked buildings 30). 26 global buildable (23 per nation).

Validation results are recorded in `docs/integration/field.md`.

## Known limitations

- While ready, multiple workers harvest the same shared pool concurrently at full rate; two
  workers therefore empty a Field twice as fast. That is intended ("two workers farm one
  field concurrently") but means the per-worker food/s is unchanged and the Field's 150 food is
  simply drained sooner.
- After depletion, workers deliver their carried load and go idle; once the Field refills they
  are not automatically re-tasked (the player, or an AI hook, must right-click/order them again).
- Without an AI hook the computer opponent never builds or tends Fields; see the unapplied
  snippet in `docs/integration/field.md`.
- The Field has no dedicated build/selection art beyond the primitive model and HUD icon; the
  selection tooltip uses the compact text line described above.
