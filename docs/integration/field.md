# Field Plot — Integration Notes

Contract: `docs/FIELD_PLOT_CONTRACT.md` · Feature doc: `docs/FIELD_PLOT.md`

## Status: all contract hooks applied; optional AI hook unapplied (snippet below)

Shared files edited (each re-read right before the edit, mtime checked against
`date +%H:%M:%S`, small targeted patches, re-read after):

- `scripts/domain/content/building_definition.gd` — `field_food_capacity`,
  `field_renew_wood_cost`, `field_renew_seconds` exports + `is_field()` + the seven validation
  error strings.
- `data/worker_specializations/farmer.tres`, `scripts/domain/content/worker_specialization_definition.gd`
  — `&"farm"` bonus kind (appended last) + description update; `VALID_RESOURCE_KINDS += &"farm"`.
- `scripts/entities/skirmish/building_entity.gd` — `_field_state`, `is_field()`,
  `ensure_field_state(ready)`, `get_field_state()`, `apply_field_visual(state)` (recursive
  `FieldCrops` / `FieldStubble` toggle), re-apply in `_ensure_visuals` / `_rebuild_visuals`,
  field re-init in `complete_upgrade`.
- `scripts/application/services/skirmish_worker_service.gd` — `assign_field`, field branch in
  `_tick_gathering`, `_is_own_field`, `_tick_field_gathering`, delivery resume in
  `_tick_delivery`.
- `scripts/application/services/skirmish_world.gd` — `field_depleted` /
  `field_renew_started` / `field_renewed` signals, `_field_depletion_notified`,
  `request_work_field`, `get_field_state`, `_tick_fields` + `_try_start_field_renew` (called
  from `advance()` right after `_tick_income`), `handle_field_depleted`, field fill in
  `handle_building_completed`, `_spawn_building` field init, guard cleanup in
  `_on_building_died`, EventBus topics `&"field_depleted"` / `&"field_renew_started"` /
  `&"field_renewed"`.
- `scripts/application/services/skirmish_content_registry.gd` — `&"building.field"` entry
  between farm and mill.
- `data/ages/outpost.tres` — `&"building.field"` appended to `unlocked_buildings`.
- `scripts/presentation/skirmish/skirmish_input_controller.gd` — own constructed field branch
  in `handle_command` (before the assign-build branch) + `_request_work_field`.
- `scripts/presentation/skirmish/skirmish_match.gd` — `_field_status_line` helper wired into
  `_building_status_text` (ready / renewing / depleted compact status + tend hint).
- `scripts/presentation/skirmish/skirmish_hud_format.gd` — `&"building.field"` in
  `BUILDING_ORDER` and `BUILDING_DISPLAY_NAMES` (`"Field"`).
- `scripts/presentation/skirmish/skirmish_hud_icons.gd` — `&"building.field"` was already in
  the building icon key list and `_draw_expansion_building` (landed concurrently by the HUD
  pass); verified, no further edit needed.
- `scripts/presentation/content/placeholder_model_factory.gd` — `&"building.field"` in
  `STRUCTURE_KEYS` / `DISPLAY_NAMES` and `FieldStructureFactory.build()` dispatch (applied at
  18:57:17 after confirming ship keys were present; re-verified at 19:06).
- `scripts/presentation/content/content_gallery.gd`, `scenes/bootstrap/content_gallery.tscn`,
  `tests/unit/test_content_models.gd` — edited at 19:04 (all three were stale 10–16 min and
  ship expansion (`unit.scout_skiff` … `unit.bombard_galleon`, 118 keys) had landed): 119
  keys, 47 structures, 34 buildings, `building.field` in `BUILDING_ORDER` / `ROW_BUILDINGS_4`
  (9 models), `Field` display name + footprint/height/mesh checks, gallery 124 label rects,
  subtitle `119 project-owned primitive placeholder models`.
- Shared count updates: `tests/unit/test_ages.gd` (Outpost 10 buildings, 30 shared buildings,
  cumulative 9/10/5, 26/18/12, 52/27/17, 60/30/20, unlock_counts 60+30+20),
  `tests/unit/test_skirmish_ages.gd` (17/26/29 → 18/27/30),
  `tests/unit/test_roster_expansion.gd` (BUILDING_FILES 34, buildable 26, cumulative
  [[9,10,5],[26,18,12],[52,27,17],[60,30,20]]), `tests/unit/test_skirmish_definitions.gd`
  (34 buildings, 26 buildable, `building.field` in expected buildable order after farm),
  `tests/unit/test_progression_conditions.gd` (unlocked buildings 29 → 30, edited at 19:09
  once the file was stale 8 min).
- `tests/unit/test_worker_specialization.gd` — farmer description, `bonus_resources` with
  `&"farm"`, `applies_to_resource(&"farm")`, compact summary `"+60% wood"`.

## CONCURRENT TARGETS NOT EDITED

- `scripts/ai/skirmish_ai_controller.gd` — was still being modified by other agents
  (mtime 19:05:48, only ~5 min stale at final check), so the optional AI hook was **not**
  applied. Exact snippet below; it is unverified against live AI tests.
- Shared gallery/test files were only touched after confirming ship-expansion work had landed
  and the files were stale ≥ 8 minutes (see above).

## Unapplied snippet — optional AI Field hook (`scripts/ai/skirmish_ai_controller.gd`)

Goal: build one Field after the Farm, have up to 2 idle workers tend a ready own Field, and
stop treating field-tending workers as idle during node reassignment. Apply only after
re-checking mtimes; then run the AI-enabled suites (`test_skirmish_world`,
`test_skirmish_naval`, `test_priest_conversion_world`, `test_ship_expansion`).

1. Constants (next to `NEW_BUILDING_IDS`):

```gdscript
## Worker-tended Field: one per AI base, tended by up to two idle workers.
const FIELD_BUILDING_ID: StringName = &"building.field"
const MAX_FIELD_TENDING_WORKERS: int = 2
```

2. `BUILD_PLAN` — insert after the farm entry; `NEW_BUILDING_IDS` — add the id so it counts
   toward `MAX_NEW_BUILDING_TYPES_PER_CYCLE`:

```gdscript
	{"id": &"building.farm", "count": 1},
	{"id": &"building.field", "count": 1},
```

```gdscript
const NEW_BUILDING_IDS: Array[StringName] = [
	&"building.farm", &"building.field", &"building.hunting_lodge",
	&"building.grand_armory", &"building.monastery",
]
```

3. In `_assign_idle_workers()`, treat field-tending gatherers as assigned (not idle) and let
   idle workers take free Field tending slots before resource nodes:

```gdscript
			var node: ResourceNodeEntity = _world.get_resource_node_by_id(worker.get_task_target_id())
			if node != null and node.is_alive() and node.get_remaining() > 0 and not node.is_naval_kind():
				var gathered: StringName = _gather_category(node)
				assigned[gathered] = int(assigned.get(gathered, 0)) + 1
				continue
			if _is_tended_field_target(worker.get_task_target_id()):
				continue
			idle_workers.append(worker)
		elif task == SkirmishUnitEntity.TASK_IDLE or task == SkirmishUnitEntity.TASK_MOVE:
			idle_workers.append(worker)
	var field_slots: Dictionary = _ready_field_slots()
	for worker: SkirmishUnitEntity in idle_workers:
		if _assign_worker_to_field(worker, field_slots):
			continue
		var kind: StringName = _pick_needed_kind(worker, assigned, desired, nodes)
```

4. New helpers (place near `_assign_idle_boats` / `_rebalance_gatherer`):

```gdscript
## True when [param target_id] is a living constructed own Field (a worker whose
## gather/deliver target is a field is employed, not idle).
func _is_tended_field_target(target_id: int) -> bool:
	var building: BuildingEntity = _world.get_building_by_id(target_id)
	return (
		building != null and building.is_alive() and building.is_constructed()
		and building.is_field() and building.owner_player_id == AI_PLAYER_ID
	)


## Remaining tending slots per ready own Field entity_id (max 2 each).
func _ready_field_slots() -> Dictionary:
	var slots: Dictionary = {}
	for building: BuildingEntity in _world.get_buildings(AI_PLAYER_ID):
		if not _is_tended_field_target(building.entity_id):
			continue
		var state: FieldState = building.get_field_state()
		if state == null or not state.is_ready() or state.get_remaining() <= 0:
			continue
		slots[building.entity_id] = MAX_FIELD_TENDING_WORKERS
	for worker: SkirmishUnitEntity in _own_workers():
		var task: StringName = worker.get_worker_task()
		if task != SkirmishUnitEntity.TASK_GATHER and task != SkirmishUnitEntity.TASK_DELIVER:
			continue
		var target_id: int = worker.get_task_target_id()
		if slots.has(target_id):
			slots[target_id] = maxi(int(slots[target_id]) - 1, 0)
	return slots


func _assign_worker_to_field(worker: SkirmishUnitEntity, field_slots: Dictionary) -> bool:
	for field_id: int in field_slots.keys():
		if int(field_slots[field_id]) <= 0:
			continue
		var ids: Array[int] = [worker.entity_id]
		if _world.request_work_field(AI_PLAYER_ID, ids, field_id):
			field_slots[field_id] = int(field_slots[field_id]) - 1
			return true
	return false
```

Notes for the applier: `FieldState` is a global `class_name` (no preload needed);
`request_work_field` returns false silently while the field is renewing/depleted so the
worker falls through to node gathering; `_assign_idle_workers` must keep skipping
field-tending workers on every cycle, otherwise `_rebalance_gatherer`/idle reassignment pulls
them back to resource nodes. Expected AI behaviour: one Field is added to the build plan
(Outpost), then up to 2 idle workers tend it whenever it is ready; when the Field depletes
they deliver their load and resume normal node gathering until the Field refills.

## Validation (final runs)

Commands (all from `/home/a/test/game`, Godot `v4.8.stable.official`):

| Check | Command | Result |
|---|---|---|
| Import | `--headless --path . --import` | exit 0, no script/parse errors |
| New + updated targeted | `SUITES="test_field_state.gd,test_skirmish_field.gd,test_worker_specialization.gd" … run_suite.gd` (in batch below) | 17 tests, 0 failed (earlier isolated run) |
| Required batch A | `SUITES="test_field_state,test_skirmish_field,test_worker_specialization,test_skirmish_world,test_harvest_world,test_roster_wave2,test_ages,test_skirmish_ages,test_skirmish_hud_icons,test_roster_expansion,test_skirmish_definitions,test_qa_content_integrity,test_progression_conditions"` | **116 tests, 0 failed** |
| `test_content_models` + `test_code_hygiene` | `SUITES="test_content_models,test_code_hygiene"` | **24 tests, 3 failed** — hygiene 4/4 pass; all 3 failures in `test_content_models` are pre-existing/concurrent building-visual work, **no `building.field` failure** |
| Content validator | `--headless --path . --script tools/run_content_validation.gd` | **PASS**, 0 errors, 7 warnings (7 uncovered-folder warnings), 176 resources, building=34 |
| Extra related | `test_content_validator`, `test_technology_tree`, `test_skirmish_hud_roster`, `test_ship_expansion`, `test_technology_graph_v2`, `test_nation_definitions` | pass; `test_skirmish_hud_roster` compiled/failed earlier (19:07) while `skirmish_hud.gd` was mid-edit by HUD pass, re-run at 19:11: 3/3 pass |

### `test_content_models.gd` remaining failures (unrelated to Field)

At the final run the 3 failing tests were `test_all_119_keys_build_valid_primitive_only_models`,
`test_building_models_fit_design_footprints`, `test_gallery_scene_instantiates_with_all_sections_and_models`.
Every failure line names a building owned by other agents' in-flight model passes:

- mesh count > 145: `building.tavern` (152), `building.command_post` (195),
  `building.grand_bastion` (160), `building.dock` (148), `building.mill` (152),
  `building.hunting_lodge` (171), `building.grand_armory` (209), `building.monastery` (197).
- footprint overhang > +0.25 m: `building.tavern` (0.29), `building.dock` (z −1.38 / pier
  1.36), `building.farm` (0.31), `building.hunting_lodge` (0.35).

`building.field` passes every model check: 141 meshes (5..145), bounds 3.18 × 3.11 × 2.63 m
(footprint 3.0 × 2.6 + 0.25 overhang; height 3.11 in 2.8–7.6 m), distinct silhouette,
team-blue recolor, `test_model_dimensions_and_distinct_silhouettes` and
`test_gallery_models_and_labels_fit_1600x900_frame` both PASS. `building_visual_kit.gd` and
`building_wave2_models_a.gd` were being modified at 19:02 by another agent; re-run
`test_content_models` after those land.

### Other notes

- `test_skirmish_hud_roster.gd` briefly failed to compile at 19:07 due to a concurrent
  `skirmish_hud.gd` edit (`get_viewport_rect()` mid-refactor); re-run at 19:11 passed 3/3.
- `building.farm` passive income was lowered separately to 0.35 food/s (Mill 0.6 food/s); `test_ages`, `test_skirmish_ages`
  and `test_skirmish_field` cover the farm-vs-field distinction.
- `skirmish_hud.gd`/`skirmish_match.gd` were edited by the HUD pass at 19:02:10; the
  `_field_status_line` helper and its call in `_building_status_text` were re-verified after
  that edit (lines ~1498 and ~1520).
